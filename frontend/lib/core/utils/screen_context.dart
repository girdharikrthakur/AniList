import 'dart:ui' show DisplayFeature, DisplayFeatureState, DisplayFeatureType;
import 'package:flutter/material.dart';
import 'package:anitrack/core/constants/app_breakpoints.dart';

enum ScreenSizeClass {
  compactMobile,
  mobile,
  tablet,
  compactDesktop,
  desktop,
  largeDesktop,
}

/// Immutable snapshot of the active viewport, safe-area cutouts, keyboard,
/// orientation, and foldable hinge posture for adaptive UI decisions.
class ScreenContext {
  final double width;
  final double height;
  final Orientation orientation;
  final EdgeInsets viewPadding;
  final EdgeInsets viewInsets;
  final List<DisplayFeature> displayFeatures;
  final ScreenSizeClass sizeClass;

  const ScreenContext._({
    required this.width,
    required this.height,
    required this.orientation,
    required this.viewPadding,
    required this.viewInsets,
    required this.displayFeatures,
    required this.sizeClass,
  });

  factory ScreenContext.of(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final viewPadding = MediaQuery.viewPaddingOf(context);
    final viewInsets = MediaQuery.viewInsetsOf(context);
    final orientation = MediaQuery.orientationOf(context);
    final displayFeatures = MediaQuery.displayFeaturesOf(context);

    final ScreenSizeClass sizeClass;
    if (size.width < 380) {
      sizeClass = ScreenSizeClass.compactMobile;
    } else if (size.width < AppBreakpoints.mobile) {
      sizeClass = ScreenSizeClass.mobile;
    } else if (size.width < AppBreakpoints.tablet) {
      sizeClass = ScreenSizeClass.tablet;
    } else if (size.width < AppBreakpoints.desktop) {
      sizeClass = ScreenSizeClass.compactDesktop;
    } else if (size.width < AppBreakpoints.largeDesktop) {
      sizeClass = ScreenSizeClass.desktop;
    } else {
      sizeClass = ScreenSizeClass.largeDesktop;
    }

    return ScreenContext._(
      width: size.width,
      height: size.height,
      orientation: orientation,
      viewPadding: viewPadding,
      viewInsets: viewInsets,
      displayFeatures: displayFeatures,
      sizeClass: sizeClass,
    );
  }

  bool get isCompactMobile => sizeClass == ScreenSizeClass.compactMobile;
  bool get isMobile => width < AppBreakpoints.mobile;
  bool get isTablet =>
      width >= AppBreakpoints.mobile && width < AppBreakpoints.desktop;
  bool get isDesktop => width >= AppBreakpoints.desktop;
  bool get isLargeDesktop => width >= AppBreakpoints.largeDesktop;

  bool get isLandscape => orientation == Orientation.landscape;
  bool get isShortViewport => height < 520;

  // Top bar / notch / system cutout detection
  double get topBarInset => viewPadding.top;
  double get bottomBarInset => viewPadding.bottom;
  double get leftCutoutInset => viewPadding.left;
  double get rightCutoutInset => viewPadding.right;
  bool get hasTopNotch => viewPadding.top > 24;
  bool get hasBottomGestureInset => viewPadding.bottom > 0;
  bool get hasHorizontalCutout =>
      viewPadding.left > 0 || viewPadding.right > 0;

  // Soft keyboard detection
  double get keyboardHeight => viewInsets.bottom;
  bool get isKeyboardVisible => viewInsets.bottom > 0;

  // Foldable / dual-screen hinge detection
  DisplayFeature? get activeHinge {
    for (final feature in displayFeatures) {
      final isHingeOrFold = feature.type == DisplayFeatureType.hinge ||
          (feature.type == DisplayFeatureType.fold &&
              feature.state == DisplayFeatureState.postureHalfOpened);
      if (isHingeOrFold) return feature;
    }
    return null;
  }

  bool get hasHinge => activeHinge != null;
  Rect? get hingeBounds => activeHinge?.bounds;

  /// Responsive horizontal content padding that clears side notches.
  EdgeInsets get safeHorizontalPadding {
    final base = isCompactMobile
        ? 12.0
        : (isMobile ? 16.0 : (isTablet ? 20.0 : 24.0));
    return EdgeInsets.only(
      left: base + leftCutoutInset,
      right: base + rightCutoutInset,
    );
  }

  /// Computes adaptive grid column counts from available width.
  int gridColumns({
    double minItemWidth = 170,
    int minColumns = 3,
    int maxColumns = 6,
  }) {
    final usableWidth =
        (width - leftCutoutInset - rightCutoutInset).clamp(0.0, AppBreakpoints.maxContentWidth);
    final raw = (usableWidth / minItemWidth).floor();
    return raw.clamp(minColumns, maxColumns);
  }

  /// Standard inter-card spacing for horizontal rails.
  double get horizontalCardSpacing => isMobile ? 8.0 : 14.0;

  /// Computes a card width for horizontal carousels so at least 3 complete
  /// cards fit horizontally across any mobile viewport (`>= 320px`).
  double horizontalCardWidth({
    double horizontalPadding = 32.0,
    double? spacing,
    double visibleCardsOnMobile = 3.35,
    double minMobileWidth = 76.0,
    double maxMobileWidth = 114.0,
    double tabletWidth = 148.0,
    double desktopWidth = 164.0,
  }) {
    if (width >= AppBreakpoints.desktop) return desktopWidth;
    if (width >= AppBreakpoints.tablet) return tabletWidth;
    if (!isMobile) return 124.0;
    final gap = spacing ?? horizontalCardSpacing;
    final usable = (width - leftCutoutInset - rightCutoutInset - horizontalPadding)
        .clamp(220.0, AppBreakpoints.mobile.toDouble());
    final raw = (usable - ((visibleCardsOnMobile - 1.0) * gap)) / visibleCardsOnMobile;
    return raw.clamp(minMobileWidth, maxMobileWidth);
  }
}
