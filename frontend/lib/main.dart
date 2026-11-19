import 'dart:async';
import 'dart:developer' as developer;
import 'dart:ui';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:anitrack/core/constants/app_constants.dart';
import 'package:anitrack/core/providers/analytics_provider.dart';
import 'package:anitrack/core/providers/data_sync_provider.dart';
import 'package:anitrack/core/router/app_router.dart';
import 'package:anitrack/core/services/app_logger.dart';
import 'package:anitrack/core/theme/app_theme.dart';
import 'package:anitrack/core/theme/theme_provider.dart';
import 'package:anitrack/core/utils/screen_context.dart';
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
        color: const Color(0xFF0F141F),
        child: SafeArea(
          child: ErrorStateWidget.fromError(
            error: details.exception,
            title: 'Display Rendering Exception',
            retryLabel: 'Return Home',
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
      ]);
    } catch (e, st) {
      developer.log('Hive initialization warning: $e', name: 'AniTrack.Hive', error: e, stackTrace: st);
    }

    // Optimize image cache for silky 120 FPS high-refresh-rate scrolling
    PaintingBinding.instance.imageCache.maximumSize = 350;
    PaintingBinding.instance.imageCache.maximumSizeBytes = 256 * 1024 * 1024; // 256 MB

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
        ref.read(dataSyncProvider.notifier).setForeground(true);
        ref.read(analyticsServiceProvider).startPeriodicFlush();
        ref.read(dataSyncProvider.notifier).checkAndSync(
              reason: 'lifecycle_resume',
              minInterval: const Duration(seconds: 5),
            );
        _startForegroundTimer();
      },
      onInactive: () {
        if (!mounted) return;
        ref.read(dataSyncProvider.notifier).setForeground(false);
        unawaited(ref.read(analyticsServiceProvider).flush());
        _stopForegroundTimer();
      },
      onPause: () {
        if (!mounted) return;
        ref.read(dataSyncProvider.notifier).setForeground(false);
        unawaited(ref.read(analyticsServiceProvider).flush());
        ref.read(analyticsServiceProvider).stopPeriodicFlush();
        _stopForegroundTimer();
      },
      onHide: () {
        if (!mounted) return;
        ref.read(dataSyncProvider.notifier).setForeground(false);
        unawaited(ref.read(analyticsServiceProvider).flush());
        _stopForegroundTimer();
      },
    );

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.read(analyticsServiceProvider).initializeHardwareTelemetry(context);
      Future.delayed(const Duration(milliseconds: 300), () {
        if (!mounted) return;
        ref.read(dataSyncProvider.notifier).checkAndSync(reason: 'startup');
        ref.read(analyticsServiceProvider).startPeriodicFlush();
        _startForegroundTimer();
      });
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      ref.read(dataSyncProvider.notifier).setForeground(true);
      ref.read(dataSyncProvider.notifier).checkAndSync(
            reason: 'window_resume',
            minInterval: const Duration(seconds: 5),
          );
    }
  }

  void _startForegroundTimer() {
    _foregroundSyncTimer ??= Timer.periodic(const Duration(seconds: 20), (_) {
      if (!mounted) return;
      ref.read(dataSyncProvider.notifier).checkAndSync(
            reason: 'foreground_periodic',
            minInterval: const Duration(seconds: 15),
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
    final fontPreset = ref.watch(fontPresetProvider);

    return MaterialApp.router(
      title: AppConstants.appName,
      debugShowCheckedModeBanner: false,
      scrollBehavior: const AppScrollBehavior(),
      theme: AppTheme.lightTheme(
        primaryColor: themePreset.primary,
        fontId: fontPreset.id,
      ),
      darkTheme: AppTheme.darkTheme(
        primaryColor: themePreset.primary,
        isOled: isOled,
        fontId: fontPreset.id,
      ),
      themeMode: themeMode,
      routerConfig: router,
      builder: (context, child) {
        final brightness = Theme.of(context).brightness;
        final isDark = brightness == Brightness.dark;
        ref.read(analyticsServiceProvider).updateScreenContext(ScreenContext.of(context));
        return AnnotatedRegion<SystemUiOverlayStyle>(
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
        );
      },
    );
  }
}
