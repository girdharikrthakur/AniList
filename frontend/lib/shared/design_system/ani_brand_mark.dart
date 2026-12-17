import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/constants/app_spacing.dart';
import 'package:anitrack/core/theme/app_colors.dart';
import 'package:anitrack/features/auth/providers/auth_state_provider.dart';
import 'package:anitrack/shared/widgets/glass_container.dart';

/// Shared AniTrack logo mark used consistently in app bars, tablet rails, and desktop sidebars.
/// Automatically switches between the classic slime (Free) and golden slime (Pro / Supporter / Admin).
class AniBrandMark extends StatelessWidget {
  static const String freeAssetPath = 'assets/icons/app_logo.png';
  static const String proAssetPath = 'assets/icons/app_logo_pro.png';

  static String assetPathFor({required bool isPro}) =>
      isPro ? proAssetPath : freeAssetPath;

  final double iconSize;
  final double padding;
  final bool showBackground;
  final bool? isProOverride;

  const AniBrandMark({
    super.key,
    this.iconSize = 36.0,
    this.padding = 0.0,
    this.showBackground = false,
    this.isProOverride,
  });

  @override
  Widget build(BuildContext context) {
    if (isProOverride != null) {
      return _buildMark(context, isPro: isProOverride!);
    }
    if (context.findAncestorWidgetOfExactType<UncontrolledProviderScope>() !=
        null) {
      return Consumer(
        builder: (ctx, ref, _) {
          final isPro =
              ref.watch(currentUserProvider)?.canUseSupporterEmblems ?? false;
          return _buildMark(ctx, isPro: isPro);
        },
      );
    }
    return _buildMark(context, isPro: false);
  }

  Widget _buildMark(BuildContext context, {required bool isPro}) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    final dpr = MediaQuery.maybeDevicePixelRatioOf(context) ?? 2.0;
    final decodeSize = (iconSize * dpr).round().clamp(32, 256);

    Widget imageWidget = Image.asset(
      assetPathFor(isPro: isPro),
      width: iconSize,
      height: iconSize,
      cacheWidth: decodeSize,
      cacheHeight: decodeSize,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.medium,
      errorBuilder: (context, error, stackTrace) => Icon(
        Symbols.movie,
        color: cs.primary,
        size: iconSize,
      ),
    );

    if (padding > 0) {
      imageWidget = Padding(
        padding: EdgeInsets.all(padding),
        child: imageWidget,
      );
    }

    if (!showBackground) {
      return SizedBox(
        width: iconSize + (padding * 2),
        height: iconSize + (padding * 2),
        child: Center(child: imageWidget),
      );
    }

    final gradientColors = isPro
        ? const [Color(0xFFF59E0B), Color(0xFFB45309)]
        : (isDark
            ? const [AppColors.primarySeed, Color(0xFFC04000)]
            : [cs.primary, cs.tertiary]);

    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: gradientColors,
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(AppRadius.chip),
        boxShadow: AppShadows.customGlow(
          context,
          color: isPro
              ? const Color(0xFFF59E0B)
              : (isDark ? AppColors.primarySeed : cs.primary),
          alpha: 0.35,
          blurRadius: 8,
          offset: const Offset(0, 2),
        ),
      ),
      child: imageWidget,
    );
  }
}
