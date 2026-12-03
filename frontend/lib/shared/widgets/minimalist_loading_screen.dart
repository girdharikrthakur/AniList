import 'package:flutter/material.dart';
import 'package:anitrack/core/constants/app_constants.dart';
import 'package:anitrack/shared/design_system/ani_brand_mark.dart';

/// A sleek, minimalist loading screen that automatically inherits the user's
/// active theme background color (OLED pure black, dark slate, or light surface)
/// and displays a gentle, hardware-accelerated breathing brand accent.
class MinimalistLoadingScreen extends StatefulWidget {
  final String? message;
  final bool showBrandName;

  const MinimalistLoadingScreen({
    super.key,
    this.message,
    this.showBrandName = true,
  });

  @override
  State<MinimalistLoadingScreen> createState() => _MinimalistLoadingScreenState();
}

class _MinimalistLoadingScreenState extends State<MinimalistLoadingScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulseController;
  late final Animation<double> _pulseAnimation;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1600),
      value: 1.0,
    );

    _pulseAnimation = Tween<double>(begin: 0.94, end: 1.04).animate(
      CurvedAnimation(
        parent: _pulseController,
        curve: Curves.easeInOutCubic,
      ),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _pulseController.stop();
      _pulseController.value = 1.0;
    } else if (!_pulseController.isAnimating) {
      _pulseController.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      body: Center(
        child: RepaintBoundary(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Subtle breathing pulsating brand icon
              ScaleTransition(
                scale: _pulseAnimation,
                child: const AniBrandMark(
                  iconSize: 64,
                  padding: 0,
                ),
              ),
              if (widget.showBrandName) ...[
                const SizedBox(height: 18),
                Text(
                  AppConstants.appName,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                    letterSpacing: 0.4,
                    color: cs.onSurface,
                  ),
                ),
              ],
              const SizedBox(height: 20),
              // Minimalist, thin themed progress indicator
              SizedBox(
                width: 28,
                height: 28,
                child: CircularProgressIndicator(
                  strokeWidth: 2.2,
                  valueColor: AlwaysStoppedAnimation<Color>(cs.primary),
                  strokeCap: StrokeCap.round,
                ),
              ),
              if (widget.message != null && widget.message!.isNotEmpty) ...[
                const SizedBox(height: 14),
                Text(
                  widget.message!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: cs.onSurfaceVariant.withValues(alpha: 0.75),
                    letterSpacing: 0.2,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
