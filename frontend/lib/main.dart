import 'dart:async';
import 'dart:developer' as developer;
import 'dart:ui';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:hive_flutter/hive_flutter.dart';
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
import 'package:anitrack/core/services/platform_notification_service.dart';
import 'package:anitrack/core/theme/app_theme.dart';
import 'package:anitrack/core/theme/theme_provider.dart';
import 'package:anitrack/core/utils/screen_context.dart';
import 'package:anitrack/l10n/generated/app_localizations.dart';
import 'package:anitrack/shared/widgets/error_state.dart';

Future<void> _safeOpenBox(String boxName) async {
  try {
    await Hive.openBox(boxName);
  } catch (e) {
    developer.log('Failed to open box $boxName, attempting recovery: $e', name: 'AniTrack.Hive');
    try {
      await Hive.deleteBoxFromDisk(boxName);
      await Hive.openBox(boxName);
    } catch (e2) {
      developer.log('Critical error recreating box $boxName: $e2', name: 'AniTrack.Hive');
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
  } else {
    cache.maximumSize = lowPowerMode ? 180 : 350;
    cache.maximumSizeBytes =
        lowPowerMode ? 128 * 1024 * 1024 : 256 * 1024 * 1024;
  }
}

void main() async {
  runZonedGuarded(() async {
    WidgetsFlutterBinding.ensureInitialized();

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
                    Navigator.maybeOf(errContext)?.popUntil((r) => r.isFirst);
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
        _safeOpenBox(AppConstants.animeBoxName),
        _safeOpenBox(AppConstants.communityBoxName),
        _safeOpenBox(AppConstants.watchlistBoxName),
        _safeOpenBox(AppConstants.settingsBoxName),
        _safeOpenBox(AppConstants.offlineQueueBoxName),
      ]);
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
  }, (error, stack) {
    developer.log('Zone caught error: $error', name: 'AniTrack.Zone', error: error, stackTrace: stack);
  });
}

class AppScrollBehavior extends MaterialScrollBehavior {
  const AppScrollBehavior();

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) {
    return const BouncingScrollPhysics(
      parent: AlwaysScrollableScrollPhysics(),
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

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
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
      onPause: () {
        if (!mounted) return;
        ref.read(dataSyncProvider.notifier).setForeground(false);
        ref.read(analyticsServiceProvider).flushPendingPersistence();
        unawaited(ref.read(analyticsServiceProvider).flush());
        ref.read(analyticsServiceProvider).stopPeriodicFlush();
        _stopForegroundTimer();
        _trimImageCacheOnBackground();
      },
      onHide: () {
        if (!mounted) return;
        ref.read(dataSyncProvider.notifier).setForeground(false);
        ref.read(analyticsServiceProvider).flushPendingPersistence();
        unawaited(ref.read(analyticsServiceProvider).flush());
        _stopForegroundTimer();
        _trimImageCacheOnBackground();
      },
    );

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(_refreshOsPowerSaveMode());
      ref.read(analyticsServiceProvider).initializeHardwareTelemetry(context);
      ref.read(platformNotificationServiceProvider).initialize(
        onTap: (route) {
          if (route != null && route.startsWith('/')) {
            ref.read(appRouterProvider).push(route);
          }
        },
      );
      ref.read(dataSyncProvider.notifier).checkAndSync(reason: 'startup');
      final initialLowPower = ref.read(effectiveLowPowerModeProvider);
      final analytics = ref.read(analyticsServiceProvider);
      analytics.setLowPowerMode(initialLowPower);
      if (!initialLowPower) {
        analytics.startPeriodicFlush();
        _startForegroundTimer();
      }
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
    WidgetsBinding.instance.removeObserver(this);
    _stopForegroundTimer();
    _lifecycleListener.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final router = ref.watch(appRouterProvider);
    final themeMode = ref.watch(themeModeProvider);
    final themePreset = ref.watch(themePresetProvider);
    final isOled = ref.watch(oledModeProvider);
    final isGlass = ref.watch(glassmorphismProvider);
    final glassTransparency = ref.watch(glassTransparencyProvider);
    final fontPreset = ref.watch(fontPresetProvider);
    final fontScale = ref.watch(fontScaleProvider);
    final appLocale = ref.watch(appLocaleProvider);
    final lowPower = ref.watch(effectiveLowPowerModeProvider);
    final effectiveGlass = isGlass && !lowPower;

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
      theme: AppTheme.lightTheme(
        primaryColor: themePreset.primary,
        preset: themePreset,
        fontId: fontPreset.id,
        glassmorphismEnabled: effectiveGlass,
        glassTransparency: glassTransparency,
      ),
      darkTheme: AppTheme.darkTheme(
        primaryColor: themePreset.primary,
        preset: themePreset,
        isOled: isOled,
        fontId: fontPreset.id,
        glassmorphismEnabled: effectiveGlass,
        glassTransparency: glassTransparency,
      ),
      themeMode: themeMode,
      routerConfig: router,
      builder: (context, child) {
        final brightness = Theme.of(context).brightness;
        final isDark = brightness == Brightness.dark;
        final systemLinearScale = MediaQuery.textScalerOf(context).scale(1.0);
        final combinedScale = (systemLinearScale * fontScale).clamp(0.75, 1.8);
        final Widget content = _AnalyticsViewportTracker(
          child: AnnotatedRegion<SystemUiOverlayStyle>(
            value: SystemUiOverlayStyle(
              statusBarColor: Colors.transparent,
              systemNavigationBarColor: Colors.transparent,
              systemNavigationBarDividerColor: Colors.transparent,
              statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
              statusBarBrightness: isDark ? Brightness.dark : Brightness.light,
              systemNavigationBarIconBrightness:
                  isDark ? Brightness.light : Brightness.dark,
            ),
            child: child ?? const SizedBox.shrink(),
          ),
        );
        if ((combinedScale - systemLinearScale).abs() < 0.001) {
          return content;
        }
        return MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(combinedScale),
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
    // Only watch MediaQuery.sizeOf here; child is passed through unchanged so Router
    // is never dirtied by analytics tracking.
    ref.read(analyticsServiceProvider).updateScreenContext(ScreenContext.of(context));
    return child;
  }
}
