import 'package:flutter/widgets.dart';

class AppSpacing {
  static const double xs = 4.0;
  static const double sm = 8.0;
  static const double md = 12.0;
  static const double lg = 16.0;
  static const double xl = 24.0;
  static const double xxl = 32.0;
  static const double xxxl = 48.0;

  static const EdgeInsets pagePadding = EdgeInsets.all(lg);
  static const EdgeInsets pageHorizontalPadding = EdgeInsets.symmetric(horizontal: lg);
}

class AppRadius {
  static const double xs = 4.0;
  static const double sm = 6.0;
  static const double md = 10.0;
  static const double lg = 14.0;
  static const double xl = 16.0;
  static const double pill = 999.0;

  static const double card = lg;
  static const double input = md;
  static const double dialog = lg;
  static const double chip = 8.0;

  static const BorderRadius cardRadius = BorderRadius.all(Radius.circular(card));
  static const BorderRadius inputRadius = BorderRadius.all(Radius.circular(input));
  static const BorderRadius dialogRadius = BorderRadius.all(Radius.circular(dialog));
  static const BorderRadius chipRadius = BorderRadius.all(Radius.circular(chip));
}

class AppDimensions {
  static const double controlSm = 32.0;
  static const double controlMd = 36.0;
  static const double controlLg = 42.0;
  static const double chipHeight = 28.0;

  static const double iconSm = 14.0;
  static const double iconMd = 16.0;
  static const double iconLg = 20.0;

  static const double authCardMaxWidth = 420.0;
  static const double readingMaxWidth = 860.0;
  static const double standardMaxWidth = 1200.0;
  static const double wideMaxWidth = 1400.0;
}
