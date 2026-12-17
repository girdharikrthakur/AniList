import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/material.dart';

/// Centralized platform capability and optimization guard so platform-specific
/// rendering, scrolling, and rasterization policies stay consistent and testable.
class PlatformGuard {
  PlatformGuard._();

  static bool get isWeb => kIsWeb;

  static bool get isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static bool get isIOS =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  /// Native touch-first mobile platforms (Android and iOS).
  static bool get isMobileTouch => isAndroid || isIOS;

  static bool get isDesktop =>
      kIsWeb ||
      (!kIsWeb &&
          (defaultTargetPlatform == TargetPlatform.windows ||
              defaultTargetPlatform == TargetPlatform.macOS ||
              defaultTargetPlatform == TargetPlatform.linux));

  /// Per-card [BackdropFilter] layers inside scrolling viewports trigger
  /// expensive offscreen render passes and framebuffer readbacks on every frame,
  /// so scrolling surfaces use lightweight translucent fills/gradients while
  /// modals and static surfaces retain live blur.
  static bool get allowInScrollBackdropBlur => false;

  /// Top chrome bars and persistent navigation surfaces skip live blur on
  /// Android Impeller GLES and Web CanvasKit to prevent full-width scroll blur
  /// passes; native desktop and iOS retain bounded chrome blur.
  static bool get allowPersistentChromeBlur => !isAndroid && !isWeb;

  /// Modals, bottom sheets, dropdowns, and toast overlays enable frosted
  /// BackdropFilter passes across mobile and desktop.
  static bool get allowModalBackdropBlur => true;

  /// Use single-pass lightweight shadows on mobile and Web CanvasKit rasterizers.
  static bool get useLightweightShadows => kIsWeb || isMobileTouch;

  /// Smoothly interpolate discrete mouse-wheel notches on native desktop;
  /// Web browsers natively coalesce and smooth wheel/trackpad events, so
  /// running a Dart Ticker on CanvasKit's single thread adds jitter.
  static bool get allowSmoothWheelScroll => !isWeb && isDesktop;

  /// Directional hover/click rail arrows benefit mouse/trackpad users on
  /// desktop/Web and are unnecessary overhead on touch mobile rails.
  static bool get showHorizontalScrollArrows => !isMobileTouch;

  /// Card hover transitions (`AnimatedContainer`, hover overlays) are inert
  /// on touch mobile devices and add unnecessary ticker overhead during scroll.
  static bool get enableHoverEffects => !isMobileTouch;

  /// Throttle mid-scroll staggered entrance allocations on touch mobile and Web.
  static bool get throttleScrollItemAnimations => isMobileTouch || isWeb;

  /// Platform-native scroll physics: Android uses Material clamping/stretch
  /// physics instead of iOS deceleration/bounce curves; iOS & desktop retain bounce.
  static ScrollPhysics scrollPhysics({
    ScrollPhysics parent = const AlwaysScrollableScrollPhysics(),
  }) {
    if (isAndroid) {
      return ClampingScrollPhysics(parent: parent);
    }
    return BouncingScrollPhysics(parent: parent);
  }

  /// Pre-warms slightly deeper offscreen viewport ahead of mobile flings so
  /// card layout and image decoding do not hitch mid-scroll.
  static double resolvedMobileCacheViewportFactor(double requested) {
    if (!isMobileTouch) return requested;
    return requested < 1.25 ? 1.25 : requested;
  }

  /// Fast stencil clipping for non-blurred card bounds across mobile, Web
  /// CanvasKit, and desktop to avoid per-card anti-aliased RRect clip paths.
  /// When live BackdropFilter blur runs inside rounded bounds, use
  /// [resolvedBlurClipBehavior] so corners stay smooth without jagged artifacts.
  static Clip get cardClipBehavior => Clip.hardEdge;

  /// Computes a memory-cache decode width scaled to slot width and capped DPR
  /// so GPU texture uploads and WebGL texImage2D calls stay proportional to
  /// rendered card dimensions.
  static int resolvedCardMemCacheWidth(
    double slotWidth, {
    double devicePixelRatio = 2.0,
    bool compact = false,
  }) {
    final safeWidth = slotWidth.isFinite && slotWidth > 0
        ? slotWidth
        : (compact ? 110.0 : 165.0);
    final cappedDpr = devicePixelRatio.clamp(1.0, isMobileTouch ? 2.0 : 2.0);
    final minPx = compact ? 140 : 180;
    final maxPx = compact ? 220 : 320;
    return (safeWidth * cappedDpr).round().clamp(minPx, maxPx);
  }

  /// Uses smooth anti-aliased corner clipping whenever a rounded BackdropFilter
  /// layer is active so Gaussian blur passes do not produce jagged corners.
  static Clip resolvedBlurClipBehavior({required bool hasBackdropBlur}) =>
      hasBackdropBlur ? Clip.antiAlias : cardClipBehavior;

  /// Caps live blur sigma within the [8.0, 12.0] raster budget band.
  static double resolvedBlurSigma(
    double requested, {
    bool isOverlayOrChrome = false,
  }) {
    if (requested <= 0) return 0.0;
    if (isAndroid) return 8.0;
    return requested.clamp(8.0, 12.0).toDouble();
  }

  /// Caps async network image fade-in duration on touch mobile and Web to reduce
  /// overlapping alpha fade layers during rapid scrolling.
  static Duration networkImageFadeDuration(Duration requested) {
    if (requested == Duration.zero) return requested;
    if (isWeb) {
      return requested.inMilliseconds > 60
          ? const Duration(milliseconds: 60)
          : requested;
    }
    if (!isMobileTouch) return requested;
    return requested.inMilliseconds > 120
        ? const Duration(milliseconds: 120)
        : requested;
  }

  /// Minimum scroll delta (px) before re-evaluating viewport visibility observers
  /// on touch mobile devices while actively scrolling.
  static double get visibilityObserverScrollDeltaThreshold =>
      isMobileTouch ? 48.0 : 0.0;
}
