import 'dart:async';
import 'dart:developer' as developer;
import 'dart:ui';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/constants/app_constants.dart';
import 'package:anitrack/core/l10n/app_locale.dart';
import 'package:anitrack/core/l10n/app_locale_provider.dart';
import 'package:anitrack/core/providers/analytics_provider.dart';
import 'package:anitrack/core/providers/data_sync_provider.dart';
import 'package:anitrack/core/providers/user_preferences_provider.dart';
import 'package:anitrack/core/router/app_router.dart';
import 'package:anitrack/core/router/routes.dart';
import 'package:anitrack/core/services/app_background_manager.dart';
import 'package:anitrack/core/services/app_logger.dart';
import 'package:anitrack/core/services/brand_icon_sync_service.dart';
import 'package:anitrack/core/services/data_cache_service.dart';
import 'package:anitrack/core/services/media_cache_manager.dart';
import 'package:anitrack/core/services/platform_notification_service.dart';
import 'package:anitrack/core/services/single_instance_guard.dart';
import 'package:anitrack/core/theme/app_colors.dart';
import 'package:anitrack/core/theme/app_theme.dart';
import 'package:anitrack/core/theme/theme_provider.dart';
import 'package:anitrack/core/utils/platform_guard.dart';
import 'package:anitrack/core/utils/screen_context.dart';
import 'package:anitrack/core/utils/scroll_activity_guard.dart';
import 'package:anitrack/features/auth/providers/auth_state_provider.dart';
import 'package:anitrack/l10n/generated/app_localizations.dart';
import 'package:anitrack/shared/design_system/ani_text_field.dart'
    show aniInputScrollPhysics;
import 'package:anitrack/shared/widgets/app_exit_confirmation_dialog.dart';
import 'package:anitrack/shared/widgets/error_state.dart';

/// Opens a Hive box safely. Only disposable catalog/community caches permit
/// delete-and-recreate recovery; user-owned boxes retry without wiping data.
Future<Box?> safeOpenBox(
  String boxName, {
  bool allowDestructiveRecovery = false,
  HiveInterface? hive,
}) async {
  final store = hive ?? Hive;
  try {
    return await store.openBox(boxName);
  } catch (e) {
    developer.log(
      'Failed to open box $boxName (destructive=$allowDestructiveRecovery): $e',
      name: 'AniTrack.Hive',
    );
    if (!allowDestructiveRecovery) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
      try {
        return await store.openBox(boxName);
      } catch (e2) {
        developer.log(
          'Retained protected box $boxName on disk after retry failure: $e2',
          name: 'AniTrack.Hive',
        );
        return null;
      }
    }
    try {
      await store.deleteBoxFromDisk(boxName);
      return await store.openBox(boxName);
    } catch (e2) {
      developer.log(
        'Critical error recreating cache box $boxName: $e2',
        name: 'AniTrack.Hive',
      );
      return null;
    }
  }
}

/// Configures [ImageCache] bounds proportionally to platform RAM budgets and power mode.
void configureAdaptiveImageCache(
  ImageCache cache, {
  TargetPlatform? platform,
  bool isWeb = kIsWeb,
  bool lowPowerMode = false,
}) {
  final target = platform ?? defaultTargetPlatform;
  final isMobile = !isWeb &&
      (target == TargetPlatform.android || target == TargetPlatform.iOS);
  if (isMobile) {
    cache.maximumSize = lowPowerMode ? 100 : 180;
    cache.maximumSizeBytes =
        lowPowerMode ? 48 * 1024 * 1024 : 96 * 1024 * 1024;
  } else if (isWeb) {
    cache.maximumSize = lowPowerMode ? 80 : 140;
    cache.maximumSizeBytes =
        lowPowerMode ? 48 * 1024 * 1024 : 96 * 1024 * 1024;
  } else {
    cache.maximumSize = lowPowerMode ? 180 : 350;
    cache.maximumSizeBytes =
        lowPowerMode ? 128 * 1024 * 1024 : 256 * 1024 * 1024;
  }
}

void main() async {
  runZonedGuarded(() async {
    WidgetsFlutterBinding.ensureInitialized();

    final hasSingleInstanceLock = await SingleInstanceGuard.instance.acquire();
    if (!hasSingleInstanceLock) {
      runApp(const _DuplicateInstanceLockedApp());
      return;
    }

    await _bootPrimaryApp();
  }, (error, stack) {
    developer.log('Zone caught error: $error', name: 'AniTrack.Zone', error: error, stackTrace: stack);
  });
}

Future<void> _bootPrimaryApp() async {
    if (!kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS)) {
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    }

    // Global Flutter framework error handling
    FlutterError.onError = (FlutterErrorDetails details) {
      FlutterError.presentError(details);
      AppLogger.instance.error(
        'FlutterError',
        details.exceptionAsString(),
        error: details.exception,
        stackTrace: details.stack,
      );
    };

    // Custom branded fallback for unhandled widget build exceptions (prevents grey screen of death)
    ErrorWidget.builder = (FlutterErrorDetails details) {
      return Material(
        color: const Color(0xFF121212),
        child: SafeArea(
          child: Builder(
            builder: (errContext) {
              final l10n = errContext.l10n;
              return ErrorStateWidget.fromError(
                error: details.exception,
                title: l10n.errorDisplayRenderingException,
                retryLabel: l10n.returnHome,
                onRetry: () {
                  try {
                    GoRouter.of(errContext).go(AppRoutes.discover);
                  } catch (_) {
                    try {
                      ProviderScope.containerOf(errContext, listen: false)
                          .read(appRouterProvider)
                          .go(AppRoutes.discover);
                    } catch (_) {
                      Navigator.maybeOf(errContext)?.popUntil((r) => r.isFirst);
                    }
                  }
                },
              );
            },
          ),
        ),
      );
    };

    // Global asynchronous platform error handling
    PlatformDispatcher.instance.onError = (error, stack) {
      AppLogger.instance.error(
        'AsyncError',
        'Uncaught asynchronous error: $error',
        error: error,
        stackTrace: stack,
      );
      return true;
    };

    // Initialize Hive offline cache concurrently for fast cold boot
    try {
      await Hive.initFlutter();
      await Future.wait([
        safeOpenBox(AppConstants.animeBoxName, allowDestructiveRecovery: true),
        safeOpenBox(AppConstants.communityBoxName, allowDestructiveRecovery: true),
        safeOpenBox(AppConstants.watchlistBoxName),
        safeOpenBox(AppConstants.settingsBoxName),
        safeOpenBox(AppConstants.offlineQueueBoxName),
      ]);
      if (Hive.isBoxOpen(AppConstants.settingsBoxName)) {
        final savedOrigin = Hive.box(AppConstants.settingsBoxName)
            .get(AppConstants.customBackendOriginKey) as String?;
        AppConstants.setCustomBackendOrigin(savedOrigin);
      }
    } catch (e, st) {
      developer.log('Hive initialization warning: $e', name: 'AniTrack.Hive', error: e, stackTrace: st);
    }

    // Configure bounded image cache appropriate for mobile vs desktop memory budgets
    configureAdaptiveImageCache(PaintingBinding.instance.imageCache);

    runApp(
      const ProviderScope(
        child: AniTrackApp(),
      ),
    );
}

class _DuplicateInstanceLockedApp extends StatefulWidget {
  const _DuplicateInstanceLockedApp();

  @override
  State<_DuplicateInstanceLockedApp> createState() =>
      _DuplicateInstanceLockedAppState();
}

class _DuplicateInstanceLockedAppState
    extends State<_DuplicateInstanceLockedApp> {
  bool _checking = false;

  Future<void> _retryAcquire() async {
    if (_checking) return;
    setState(() => _checking = true);
    final acquired = await SingleInstanceGuard.instance.acquire();
    if (acquired) {
      await _bootPrimaryApp();
      return;
    }
    if (mounted) {
      setState(() => _checking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: AppConstants.appName,
      theme: ThemeData.dark(useMaterial3: true),
      home: Scaffold(
        backgroundColor: const Color(0xFF0B0E14),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: const Color(0xFF141822),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.12),
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 52,
                      height: 52,
                      decoration: BoxDecoration(
                        color: const Color(0xFFEA580C).withValues(alpha: 0.16),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Symbols.lock,
                        color: Color(0xFFEA580C),
                        size: 26,
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'AniTrack is already open',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Only one active instance can run at a time to protect your local watchlist and cache.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 13.5,
                        height: 1.45,
                        color: Colors.white.withValues(alpha: 0.72),
                      ),
                    ),
                    const SizedBox(height: 20),
                    FilledButton.icon(
                      onPressed: _checking ? null : _retryAcquire,
                      icon: Icon(_checking ? Symbols.progress_activity : Symbols.refresh, size: 18),
                      label: Text(_checking ? 'Checking...' : 'Check Again'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class AppScrollBehavior extends MaterialScrollBehavior {
  const AppScrollBehavior();

  static bool _isInsideEditableInput(BuildContext context) {
    if (context.widget is EditableText) return true;
    return context.findAncestorStateOfType<EditableTextState>() != null ||
        context.findAncestorWidgetOfExactType<EditableText>() != null;
  }

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) {
    // Prevent editable inputs from inheriting bouncing / always-scrollable
    // physics, which otherwise causes a rubber-band spring drag effect.
    if (_isInsideEditableInput(context)) {
      return aniInputScrollPhysics;
    }
    return PlatformGuard.scrollPhysics(
      parent: const AlwaysScrollableScrollPhysics(),
    );
  }

  @override
  Set<PointerDeviceKind> get dragDevices => {
        PointerDeviceKind.touch,
        PointerDeviceKind.mouse,
        PointerDeviceKind.trackpad,
        PointerDeviceKind.stylus,
      };
}

class AniTrackApp extends ConsumerStatefulWidget {
  const AniTrackApp({super.key});

  @override
  ConsumerState<AniTrackApp> createState() => _AniTrackAppState();
}

class _AniTrackAppState extends ConsumerState<AniTrackApp>
    with WidgetsBindingObserver {
  late final AppLifecycleListener _lifecycleListener;
  Timer? _foregroundSyncTimer;
  Timer? _deferredMaintenanceTimer;
  DateTime? _lastBgCleanupAt;
  bool _exitPromptOpen = false;
  bool _exitConfirmed = false;
  Object? _cachedLightKey;
  ThemeData? _cachedLightTheme;
  Object? _cachedDarkKey;
  ThemeData? _cachedDarkTheme;
  SystemUiOverlayStyle? _lastOverlayStyle;

  Future<bool> _promptExitConfirmation() async {
    if (_exitConfirmed) return true;
    final ctx = rootNavigatorKey.currentContext;
    if (ctx == null || !ctx.mounted) return true;
    if (_exitPromptOpen) return false;
    _exitPromptOpen = true;
    try {
      final choice = await showAppExitConfirmationDialog(
        ctx,
        showMinimizeOption: false,
      );
      if (choice == AppExitChoice.exit) {
        _exitConfirmed = true;
        return true;
      }
      return false;
    } finally {
      _exitPromptOpen = false;
    }
  }

  void _handleBackgroundTransition({required bool stopPeriodicAnalytics}) {
    if (!mounted) return;
    ref.read(dataSyncProvider.notifier).setForeground(false);
    ref.read(analyticsServiceProvider).flushPendingPersistence();
    unawaited(ref.read(analyticsServiceProvider).flush());
    if (stopPeriodicAnalytics) {
      ref.read(analyticsServiceProvider).stopPeriodicFlush();
    }
    _stopForegroundTimer();
    _trimImageCacheOnBackground();

    final now = DateTime.now();
    if (_lastBgCleanupAt != null &&
        now.difference(_lastBgCleanupAt!) < const Duration(minutes: 5)) {
      return;
    }
    _lastBgCleanupAt = now;
    final prefs = ref.read(userPreferencesProvider);
    unawaited(ref.read(dataCacheServiceProvider).pruneExpiredAndOversized(
          retentionDays: prefs.cacheRetentionDays,
        ));
    unawaited(AniMediaCacheManager.instance.enforcePolicy(
          retentionDays: prefs.cacheRetentionDays,
          maxSizeMb: prefs.cacheMaxSizeMb,
        ));
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    AppBackgroundManager.registerCloseHandler(_promptExitConfirmation);
    _lifecycleListener = AppLifecycleListener(
      onResume: () {
        if (!mounted) return;
        unawaited(_refreshOsPowerSaveMode());
        final lowPower = ref.read(effectiveLowPowerModeProvider);
        ref.read(dataSyncProvider.notifier).setForeground(true);
        if (!lowPower) {
          ref.read(analyticsServiceProvider).startPeriodicFlush();
          _startForegroundTimer();
        }
        ref.read(dataSyncProvider.notifier).checkAndSync(
              reason: 'lifecycle_resume',
              minInterval: lowPower
                  ? const Duration(seconds: 60)
                  : const Duration(seconds: 5),
            );
      },
      onInactive: () {
        if (!mounted) return;
        ref.read(dataSyncProvider.notifier).setForeground(false);
        ref.read(analyticsServiceProvider).flushPendingPersistence();
        unawaited(ref.read(analyticsServiceProvider).flush());
        _stopForegroundTimer();
      },
      onPause: () => _handleBackgroundTransition(stopPeriodicAnalytics: true),
      onHide: () => _handleBackgroundTransition(stopPeriodicAnalytics: false),
      onExitRequested: () async {
        final ok = await _promptExitConfirmation();
        return ok ? AppExitResponse.exit : AppExitResponse.cancel;
      },
    );

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(_refreshOsPowerSaveMode());
      ref.read(analyticsServiceProvider).initializeHardwareTelemetry(context);
      ref.read(platformNotificationServiceProvider).initialize(
        onTap: (route) {
          final safeRoute = AppRoutes.sanitizeInternalDeepLink(route);
          if (safeRoute != null) {
            ref.read(appRouterProvider).push(safeRoute);
          }
        },
      );
      ref.read(dataSyncProvider.notifier).checkAndSync(reason: 'startup');
      final initialPrefs = ref.read(userPreferencesProvider);
      ref.read(dataCacheServiceProvider).updatePolicy(
            retentionDays: initialPrefs.cacheRetentionDays,
          );
      // Defer background cache maintenance so first-frame paint & initial catalog
      // hydration run uncontested on cold start.
      _deferredMaintenanceTimer = Timer(const Duration(seconds: 3), () {
        if (!mounted) return;
        final prefs = ref.read(userPreferencesProvider);
        unawaited(ref.read(dataCacheServiceProvider).pruneExpiredAndOversized(
              retentionDays: prefs.cacheRetentionDays,
            ));
        unawaited(AniMediaCacheManager.instance.enforcePolicy(
              retentionDays: prefs.cacheRetentionDays,
              maxSizeMb: prefs.cacheMaxSizeMb,
            ));
      });
      final initialLowPower = ref.read(effectiveLowPowerModeProvider);
      final analytics = ref.read(analyticsServiceProvider);
      analytics.setLowPowerMode(initialLowPower);
      if (!initialLowPower) {
        analytics.startPeriodicFlush();
        _startForegroundTimer();
      }
      unawaited(
        BrandIconSyncService.sync(
          isPro: ref.read(currentUserProvider)?.canUseSupporterEmblems ?? false,
        ),
      );
    });
  }

  Future<void> _refreshOsPowerSaveMode() async {
    final active = await AppBackgroundManager.isPowerSaveMode();
    if (!mounted) return;
    if (ref.read(osPowerSaveModeProvider) != active) {
      ref.read(osPowerSaveModeProvider.notifier).state = active;
    }
  }

  void _trimImageCacheOnBackground() {
    if (!kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS)) {
      PaintingBinding.instance.imageCache.clearLiveImages();
    }
  }

  @override
  void didHaveMemoryPressure() {
    super.didHaveMemoryPressure();
    PaintingBinding.instance.imageCache.clearLiveImages();
    PaintingBinding.instance.imageCache.clear();
  }

  void _startForegroundTimer() {
    if (ref.read(effectiveLowPowerModeProvider)) return;
    _foregroundSyncTimer ??= Timer.periodic(const Duration(seconds: 90), (_) {
      if (!mounted || ref.read(effectiveLowPowerModeProvider)) return;
      ref.read(dataSyncProvider.notifier).checkAndSync(
            reason: 'foreground_periodic',
            minInterval: const Duration(seconds: 60),
          );
    });
  }

  void _stopForegroundTimer() {
    _foregroundSyncTimer?.cancel();
    _foregroundSyncTimer = null;
  }

  @override
  void dispose() {
    AppBackgroundManager.registerCloseHandler(null);
    WidgetsBinding.instance.removeObserver(this);
    _deferredMaintenanceTimer?.cancel();
    _deferredMaintenanceTimer = null;
    _stopForegroundTimer();
    _lifecycleListener.dispose();
    super.dispose();
  }

  ThemeData _resolveLightTheme({
    required ThemePreset preset,
    required Color? customAccentColor,
    required Color? customSecondaryColor,
    required Color? customBackgroundColor,
    required Color? customForegroundColor,
    required Color? customTextColor,
    required Color? customBorderColor,
    required Color? customShadowColor,
    required bool highContrast,
    required String densityMode,
    required String gridCardSize,
    required String listCardSize,
    required String cornerStyle,
    required String shadowMode,
    required String contentWidthMode,
    required String fontId,
    required int fontWeightStep,
    required bool glassmorphismEnabled,
    required double glassTransparency,
    required bool tabularNumerals,
    required bool reducedMotion,
  }) {
    final key = Object.hashAll([
      preset.id,
      customAccentColor?.toARGB32(),
      customSecondaryColor?.toARGB32(),
      customBackgroundColor?.toARGB32(),
      customForegroundColor?.toARGB32(),
      customTextColor?.toARGB32(),
      customBorderColor?.toARGB32(),
      customShadowColor?.toARGB32(),
      highContrast,
      densityMode,
      gridCardSize,
      listCardSize,
      cornerStyle,
      shadowMode,
      contentWidthMode,
      fontId,
      fontWeightStep,
      glassmorphismEnabled,
      glassTransparency,
      tabularNumerals,
      reducedMotion,
    ]);
    if (_cachedLightTheme != null && _cachedLightKey == key) {
      return _cachedLightTheme!;
    }
    _cachedLightKey = key;
    return _cachedLightTheme = AppTheme.lightTheme(
      primaryColor: preset.primary,
      preset: preset,
      customAccentColor: customAccentColor,
      customSecondaryColor: customSecondaryColor,
      customBackgroundColor: customBackgroundColor,
      customForegroundColor: customForegroundColor,
      customTextColor: customTextColor,
      customBorderColor: customBorderColor,
      customShadowColor: customShadowColor,
      highContrast: highContrast,
      densityMode: densityMode,
      gridCardSize: gridCardSize,
      listCardSize: listCardSize,
      cornerStyle: cornerStyle,
      shadowMode: shadowMode,
      contentWidthMode: contentWidthMode,
      fontId: fontId,
      fontWeightStep: fontWeightStep,
      glassmorphismEnabled: glassmorphismEnabled,
      glassTransparency: glassTransparency,
      tabularNumerals: tabularNumerals,
      reducedMotion: reducedMotion,
    );
  }

  ThemeData _resolveDarkTheme({
    required ThemePreset preset,
    required Color? customAccentColor,
    required Color? customSecondaryColor,
    required Color? customBackgroundColor,
    required Color? customForegroundColor,
    required Color? customTextColor,
    required Color? customBorderColor,
    required Color? customShadowColor,
    required bool isOled,
    required bool highContrast,
    required String densityMode,
    required String gridCardSize,
    required String listCardSize,
    required String cornerStyle,
    required String shadowMode,
    required String contentWidthMode,
    required String fontId,
    required int fontWeightStep,
    required bool glassmorphismEnabled,
    required double glassTransparency,
    required bool tabularNumerals,
    required bool reducedMotion,
  }) {
    final key = Object.hashAll([
      preset.id,
      customAccentColor?.toARGB32(),
      customSecondaryColor?.toARGB32(),
      customBackgroundColor?.toARGB32(),
      customForegroundColor?.toARGB32(),
      customTextColor?.toARGB32(),
      customBorderColor?.toARGB32(),
      customShadowColor?.toARGB32(),
      isOled,
      highContrast,
      densityMode,
      gridCardSize,
      listCardSize,
      cornerStyle,
      shadowMode,
      contentWidthMode,
      fontId,
      fontWeightStep,
      glassmorphismEnabled,
      glassTransparency,
      tabularNumerals,
      reducedMotion,
    ]);
    if (_cachedDarkTheme != null && _cachedDarkKey == key) {
      return _cachedDarkTheme!;
    }
    _cachedDarkKey = key;
    return _cachedDarkTheme = AppTheme.darkTheme(
      primaryColor: preset.primary,
      preset: preset,
      customAccentColor: customAccentColor,
      customSecondaryColor: customSecondaryColor,
      customBackgroundColor: customBackgroundColor,
      customForegroundColor: customForegroundColor,
      customTextColor: customTextColor,
      customBorderColor: customBorderColor,
      customShadowColor: customShadowColor,
      isOled: isOled,
      highContrast: highContrast,
      densityMode: densityMode,
      gridCardSize: gridCardSize,
      listCardSize: listCardSize,
      cornerStyle: cornerStyle,
      shadowMode: shadowMode,
      contentWidthMode: contentWidthMode,
      fontId: fontId,
      fontWeightStep: fontWeightStep,
      glassmorphismEnabled: glassmorphismEnabled,
      glassTransparency: glassTransparency,
      tabularNumerals: tabularNumerals,
      reducedMotion: reducedMotion,
    );
  }

  @override
  Widget build(BuildContext context) {
    final router = ref.watch(appRouterProvider);
    final themeMode = ref.watch(themeModeProvider);
    final themePreset = ref.watch(themePresetProvider);
    final customAccentColor = ref.watch(customAccentColorProvider);
    final customSecondaryColor = ref.watch(customSecondaryColorProvider);
    final customBackgroundColor = ref.watch(customBackgroundColorProvider);
    final customForegroundColor = ref.watch(customForegroundColorProvider);
    final customTextColor = ref.watch(customTextColorProvider);
    final customBorderColor = ref.watch(customBorderColorProvider);
    final customShadowColor = ref.watch(customShadowColorProvider);
    final isOled = ref.watch(oledModeProvider);
    final isHighContrast = ref.watch(highContrastModeProvider);
    final densityMode = ref.watch(densityModeProvider);
    final gridCardSize = ref.watch(gridCardSizeProvider);
    final listCardSize = ref.watch(listCardSizeProvider);
    final cornerStyle = ref.watch(cornerStyleProvider);
    final shadowMode = ref.watch(shadowModeProvider);
    final contentWidthMode = ref.watch(contentWidthModeProvider);
    final glassTransparency = ref.watch(glassTransparencyProvider);
    final fontPreset = ref.watch(fontPresetProvider);
    final fontScale = ref.watch(fontScaleProvider);
    final fontWeightStep = ref.watch(fontWeightStepProvider);
    final tabularNumerals = ref.watch(tabularNumeralsProvider);
    final reducedMotion = ref.watch(reducedMotionProvider);
    final appLocale = ref.watch(appLocaleProvider);
    final glassWanted = ref.watch(glassmorphismProvider);
    final lowPower = ref.watch(effectiveLowPowerModeProvider);
    final effectiveGlass = glassWanted && !isHighContrast && !lowPower;

    ref.listen<bool>(
      currentUserProvider.select((u) => u?.canUseSupporterEmblems ?? false),
      (_, nextIsPro) {
        unawaited(BrandIconSyncService.sync(isPro: nextIsPro));
      },
    );

    ref.listen<bool>(effectiveLowPowerModeProvider, (_, nextLowPower) {
      configureAdaptiveImageCache(
        PaintingBinding.instance.imageCache,
        lowPowerMode: nextLowPower,
      );
      final analytics = ref.read(analyticsServiceProvider);
      analytics.setLowPowerMode(nextLowPower);
      if (nextLowPower) {
        _stopForegroundTimer();
      } else {
        _startForegroundTimer();
        analytics.startPeriodicFlush();
      }
    });

    return MaterialApp.router(
      onGenerateTitle: (ctx) => ctx.l10n.appTitle,
      debugShowCheckedModeBanner: false,
      locale: appLocale,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      scrollBehavior: const AppScrollBehavior(),
      themeAnimationDuration: Duration.zero,
      theme: _resolveLightTheme(
        preset: themePreset,
        customAccentColor: customAccentColor,
        customSecondaryColor: customSecondaryColor,
        customBackgroundColor: customBackgroundColor,
        customForegroundColor: customForegroundColor,
        customTextColor: customTextColor,
        customBorderColor: customBorderColor,
        customShadowColor: customShadowColor,
        highContrast: isHighContrast,
        densityMode: densityMode,
        gridCardSize: gridCardSize,
        listCardSize: listCardSize,
        cornerStyle: cornerStyle,
        shadowMode: shadowMode,
        contentWidthMode: contentWidthMode,
        fontId: fontPreset.id,
        fontWeightStep: fontWeightStep,
        glassmorphismEnabled: effectiveGlass,
        glassTransparency: glassTransparency,
        tabularNumerals: tabularNumerals,
        reducedMotion: reducedMotion,
      ),
      darkTheme: _resolveDarkTheme(
        preset: themePreset,
        customAccentColor: customAccentColor,
        customSecondaryColor: customSecondaryColor,
        customBackgroundColor: customBackgroundColor,
        customForegroundColor: customForegroundColor,
        customTextColor: customTextColor,
        customBorderColor: customBorderColor,
        customShadowColor: customShadowColor,
        isOled: isOled,
        highContrast: isHighContrast,
        densityMode: densityMode,
        gridCardSize: gridCardSize,
        listCardSize: listCardSize,
        cornerStyle: cornerStyle,
        shadowMode: shadowMode,
        contentWidthMode: contentWidthMode,
        fontId: fontPreset.id,
        fontWeightStep: fontWeightStep,
        glassmorphismEnabled: effectiveGlass,
        glassTransparency: glassTransparency,
        tabularNumerals: tabularNumerals,
        reducedMotion: reducedMotion,
      ),
      themeMode: themeMode,
      routerConfig: router,
      builder: (context, child) {
        final theme = Theme.of(context);
        final isDark = theme.brightness == Brightness.dark;
        final navBarColor = theme.colorScheme.surface;
        final overlayStyle = SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          systemNavigationBarColor: navBarColor,
          systemNavigationBarDividerColor: navBarColor,
          systemNavigationBarContrastEnforced: false,
          statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
          statusBarBrightness: isDark ? Brightness.dark : Brightness.light,
          systemNavigationBarIconBrightness:
              isDark ? Brightness.light : Brightness.dark,
        );
        if (_lastOverlayStyle != overlayStyle) {
          _lastOverlayStyle = overlayStyle;
          SystemChrome.setSystemUIOverlayStyle(overlayStyle);
        }
        final systemLinearScale = MediaQuery.textScalerOf(context).scale(1.0);
        final combinedScale = (systemLinearScale * fontScale).clamp(0.75, 1.8);
        final Widget content = ScrollActivityObserver(
          child: _AnalyticsViewportTracker(
            child: AnnotatedRegion<SystemUiOverlayStyle>(
              value: overlayStyle,
              child: child ?? const SizedBox.shrink(),
            ),
          ),
        );
        final needsScale = (combinedScale - systemLinearScale).abs() >= 0.001;
        if (!needsScale && !reducedMotion) {
          return content;
        }
        final mq = MediaQuery.of(context);
        return MediaQuery(
          data: mq.copyWith(
            textScaler: needsScale ? TextScaler.linear(combinedScale) : null,
            disableAnimations: reducedMotion ? true : mq.disableAnimations,
          ),
          child: content,
        );
      },
    );
  }
}

class _AnalyticsViewportTracker extends ConsumerWidget {
  final Widget child;

  const _AnalyticsViewportTracker({required this.child});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Subscribe strictly to viewport dimensions/cutouts, not keyboard viewInsets,
    // so soft keyboard animations do not cascade updates across the app root.
    ref
        .read(analyticsServiceProvider)
        .updateScreenContext(ScreenContext.viewportOf(context));
    return child;
  }
}
