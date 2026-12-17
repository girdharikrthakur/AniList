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

/// Immutable, alignment-safe spacing and sizing table driven by the user's
/// 3-level Compactness / Information Density preference (`'compact' | 'comfortable' | 'spacious'`).
///
/// Vertical rhythm scales generously (`0.78×` / `1.00×` / `1.22×`), while
/// horizontal control padding (`controlPadH`) and button-row gaps (`buttonRowGap`)
/// stay tightly bounded so switching to `Spacious` never pushes single-row
/// buttons onto a second line or wraps single words onto two lines.
@immutable
class AniDensityTokens {
  final String mode;
  final double xs;
  final double sm;
  final double md;
  final double lg;
  final double xl;
  final double xxl;
  final double pagePadH;
  final double pagePadV;
  final double cardPad;
  final double cardGap;
  final double gridGap;
  final double controlHeightSm;
  final double controlHeightMd;
  final double controlHeightLg;
  final double chipHeight;
  final double controlPadH;
  final double buttonRowGap;
  final double dialogPadH;
  final double dialogPadV;
  final double dialogInsetH;
  final double dialogInsetV;
  final double navItemHeight;
  final double navPadH;
  final double navPadV;
  final double sectionGap;

  const AniDensityTokens({
    required this.mode,
    required this.xs,
    required this.sm,
    required this.md,
    required this.lg,
    required this.xl,
    required this.xxl,
    required this.pagePadH,
    required this.pagePadV,
    required this.cardPad,
    required this.cardGap,
    required this.gridGap,
    required this.controlHeightSm,
    required this.controlHeightMd,
    required this.controlHeightLg,
    required this.chipHeight,
    required this.controlPadH,
    required this.buttonRowGap,
    required this.dialogPadH,
    required this.dialogPadV,
    required this.dialogInsetH,
    required this.dialogInsetV,
    required this.navItemHeight,
    required this.navPadH,
    required this.navPadV,
    required this.sectionGap,
  });

  static const AniDensityTokens compact = AniDensityTokens(
    mode: 'compact',
    xs: 3.0,
    sm: 6.0,
    md: 9.0,
    lg: 12.0,
    xl: 18.0,
    xxl: 24.0,
    pagePadH: 12.0,
    pagePadV: 10.0,
    cardPad: 10.0,
    cardGap: 8.0,
    gridGap: 8.0,
    controlHeightSm: 29.0,
    controlHeightMd: 33.0,
    controlHeightLg: 39.0,
    chipHeight: 25.0,
    controlPadH: 10.0,
    buttonRowGap: 6.0,
    dialogPadH: 14.0,
    dialogPadV: 12.0,
    dialogInsetH: 16.0,
    dialogInsetV: 18.0,
    navItemHeight: 36.0,
    navPadH: 10.0,
    navPadV: 7.0,
    sectionGap: 12.0,
  );

  static const AniDensityTokens comfortable = AniDensityTokens(
    mode: 'comfortable',
    xs: 4.0,
    sm: 8.0,
    md: 12.0,
    lg: 16.0,
    xl: 24.0,
    xxl: 32.0,
    pagePadH: 16.0,
    pagePadV: 14.0,
    cardPad: 14.0,
    cardGap: 12.0,
    gridGap: 12.0,
    controlHeightSm: 32.0,
    controlHeightMd: 36.0,
    controlHeightLg: 42.0,
    chipHeight: 28.0,
    controlPadH: 12.0,
    buttonRowGap: 8.0,
    dialogPadH: 18.0,
    dialogPadV: 16.0,
    dialogInsetH: 20.0,
    dialogInsetV: 24.0,
    navItemHeight: 42.0,
    navPadH: 12.0,
    navPadV: 9.0,
    sectionGap: 16.0,
  );

  static const AniDensityTokens spacious = AniDensityTokens(
    mode: 'spacious',
    xs: 5.0,
    sm: 10.0,
    md: 15.0,
    lg: 20.0,
    xl: 28.0,
    xxl: 38.0,
    pagePadH: 20.0,
    pagePadV: 18.0,
    cardPad: 18.0,
    cardGap: 15.0,
    gridGap: 16.0,
    controlHeightSm: 35.0,
    controlHeightMd: 39.0,
    controlHeightLg: 46.0,
    chipHeight: 31.0,
    // Deliberately bounded horizontally so single-row button bars never wrap.
    controlPadH: 13.0,
    buttonRowGap: 9.0,
    dialogPadH: 22.0,
    dialogPadV: 20.0,
    dialogInsetH: 24.0,
    dialogInsetV: 26.0,
    navItemHeight: 48.0,
    navPadH: 13.0,
    navPadV: 11.0,
    sectionGap: 22.0,
  );

  static AniDensityTokens resolve(String mode) => switch (mode) {
        'compact' => compact,
        'spacious' => spacious,
        _ => comfortable,
      };

  EdgeInsets get pagePadding =>
      EdgeInsets.symmetric(horizontal: pagePadH, vertical: pagePadV);
  EdgeInsets get pageHorizontalPadding =>
      EdgeInsets.symmetric(horizontal: pagePadH);
  EdgeInsets get cardPadding => EdgeInsets.all(cardPad);
  EdgeInsets get dialogPadding =>
      EdgeInsets.symmetric(horizontal: dialogPadH, vertical: dialogPadV);
  EdgeInsets get dialogInsetPadding =>
      EdgeInsets.symmetric(horizontal: dialogInsetH, vertical: dialogInsetV);
  EdgeInsets get dialogHeaderPadding => EdgeInsets.fromLTRB(
        dialogPadH,
        dialogPadV,
        dialogPadH - 6.0,
        dialogPadV - 4.0,
      );
  EdgeInsets get dialogActionsPadding => EdgeInsets.symmetric(
        horizontal: dialogPadH - 4.0,
        vertical: sm + 2.0,
      );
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
