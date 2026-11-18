import 'package:flutter/widgets.dart';

class AppBreakpoints {
  /// Compact mobile breakpoint (small phones): < 380px width
  static const double compactMobile = 380.0;

  /// Mobile breakpoint (phones): < 600px width
  static const double mobile = 600.0;

  /// Tablet upper-bound / compact desktop threshold: 600px - 899px (tablet), 900px - 1199px (compact desktop)
  static const double tablet = 900.0;

  /// Compact desktop / landscape tablet breakpoint: 900px - 1199px
  static const double compactDesktop = 900.0;

  /// Desktop breakpoint: 1200px - 1599px
  static const double desktop = 1200.0;

  /// Large Desktop / Ultrawide breakpoint: >= 1600px
  static const double largeDesktop = 1600.0;

  /// Max content width for desktop screens to prevent awkward ultrawide stretching
  static const double maxContentWidth = 1400.0;

  static bool isMobile(BuildContext context) => MediaQuery.sizeOf(context).width < mobile;
  static bool isTablet(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    return w >= mobile && w < desktop;
  }
  static bool isTabletOrLarger(BuildContext context) => MediaQuery.sizeOf(context).width >= mobile;
  static bool isDesktop(BuildContext context) => MediaQuery.sizeOf(context).width >= desktop;
  static bool isLargeDesktop(BuildContext context) => MediaQuery.sizeOf(context).width >= largeDesktop;
}
