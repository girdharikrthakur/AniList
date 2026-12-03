import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/theme/app_theme.dart';
import 'package:anitrack/core/theme/app_transitions.dart';
import 'package:anitrack/shared/widgets/glass_container.dart';

class AniBottomSheet extends StatelessWidget {
  final IconData? icon;
  final String? title;
  final String? subtitle;
  final Widget child;
  final double maxWidth;
  final double initialChildSize;
  final double minChildSize;
  final double maxChildSize;

  const AniBottomSheet({
    super.key,
    this.icon,
    this.title,
    this.subtitle,
    required this.child,
    this.maxWidth = 640.0,
    this.initialChildSize = 0.75,
    this.minChildSize = 0.4,
    this.maxChildSize = 0.95,
  });

  static Future<T?> show<T>({
    required BuildContext context,
    IconData? icon,
    String? title,
    String? subtitle,
    required Widget child,
    double maxWidth = 640.0,
    double initialChildSize = 0.75,
  }) {
    return showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.42),
      sheetAnimationStyle: AnimationStyle(
        duration: AppMotion.sheetDuration,
        reverseDuration: AppMotion.dialogReverseDuration,
        curve: AppMotion.enterCurve,
        reverseCurve: AppMotion.exitCurve,
      ),
      builder: (ctx) {
        final glassEnabled = AniSurfaceStyle.isGlassEnabled(ctx);
        return Stack(
          children: [
            if (glassEnabled)
              Positioned.fill(
                child: IgnorePointer(
                  child: RepaintBoundary(
                    child: BackdropFilter(
                      filter: ImageFilter.blur(
                        sigmaX: AppSurfaces.defaultBlurSigma,
                        sigmaY: AppSurfaces.defaultBlurSigma,
                      ),
                      child: const SizedBox.expand(),
                    ),
                  ),
                ),
              ),
            RepaintBoundary(
              child: AniBottomSheet(
                icon: icon,
                title: title,
                subtitle: subtitle,
                maxWidth: maxWidth,
                initialChildSize: initialChildSize,
                child: child,
              ),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final sheetBorder = AppSurfaces.borderColor(
      context,
      tier: GlassSurfaceTier.overlay,
    );

    return Align(
      alignment: Alignment.bottomCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: DraggableScrollableSheet(
          expand: false,
          initialChildSize: initialChildSize,
          minChildSize: minChildSize,
          maxChildSize: maxChildSize,
          builder: (context, scrollController) {
            return Container(
              decoration: BoxDecoration(
                gradient: AppSurfaces.cardGradient(
                  context,
                  tier: GlassSurfaceTier.overlay,
                ),
                borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
                border: Border(
                  top: BorderSide(color: sheetBorder, width: 1),
                  left: BorderSide(color: sheetBorder, width: 1),
                  right: BorderSide(color: sheetBorder, width: 1),
                ),
                boxShadow: AppShadows.elevation2(context),
              ),
              child: GlassSurfaceScope(
                insideGlassSurface: true,
                child: Column(
                children: [
                  // Drag Handle
                  Center(
                    child: Container(
                      margin: const EdgeInsets.only(top: 10, bottom: 8),
                      width: 36,
                      height: 4,
                      decoration: BoxDecoration(
                        color: colorScheme.onSurfaceVariant.withValues(alpha: 0.35),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),

                  // Header (if provided)
                  if (title != null) ...[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(18, 4, 12, 10),
                      child: Row(
                        children: [
                          if (icon != null) ...[
                            Container(
                              padding: const EdgeInsets.all(6),
                              decoration: BoxDecoration(
                                color: colorScheme.primary.withValues(alpha: 0.16),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Icon(icon, size: 16, color: colorScheme.primary),
                            ),
                            const SizedBox(width: 10),
                          ],
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  title!,
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                if (subtitle != null) ...[
                                  const SizedBox(height: 1),
                                  Text(
                                    subtitle!,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: colorScheme.onSurfaceVariant,
                                      fontSize: 11,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            icon: Icon(Symbols.close, size: 18, color: colorScheme.onSurfaceVariant),
                            onPressed: () => Navigator.of(context).pop(),
                          ),
                        ],
                      ),
                    ),
                    const Divider(height: 1, thickness: 0.5),
                  ],

                  // Body (inherits PrimaryScrollController so DraggableScrollableSheet drags smoothly)
                  Expanded(
                    child: PrimaryScrollController(
                      controller: scrollController,
                      child: child,
                    ),
                  ),
                ],
              ),
              ),
            );
          },
        ),
      ),
    );
  }
}
