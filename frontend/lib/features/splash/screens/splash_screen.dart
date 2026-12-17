import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:anitrack/core/providers/user_preferences_provider.dart';
import 'package:anitrack/core/router/routes.dart';
import 'package:anitrack/core/services/platform_notification_service.dart';
import 'package:anitrack/core/theme/app_transitions.dart';
import 'package:anitrack/features/auth/providers/auth_state_provider.dart';
import 'package:anitrack/shared/design_system/ani_brand_mark.dart';

/// Modern, cinematic, 120 FPS splash screen for AniTrack.
/// Adheres strictly to Zero-Emoji and No-Star-Icons design rules,
/// featuring custom geometric vector branding, ambient aura, and fluid hand-off.
class SplashScreen extends ConsumerStatefulWidget {
  const SplashScreen({super.key});

  @override
  ConsumerState<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends ConsumerState<SplashScreen>
    with TickerProviderStateMixin {
  late final AnimationController _entranceCtrl;
  late final AnimationController _pulseCtrl;
  late final Animation<double> _logoScale;
  late final Animation<double> _logoFade;
  late final Animation<double> _textFade;
  late final Animation<Offset> _textSlide;

  String _statusText = 'Initializing AniTrack Core...';
  Timer? _statusTimer1;
  Timer? _statusTimer2;
  Timer? _navigationTimer;

  @override
  void initState() {
    super.initState();

    _entranceCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );

    _pulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2200),
    )..repeat(reverse: true);

    _logoScale = Tween<double>(begin: 0.8, end: 1.0).animate(
      CurvedAnimation(
        parent: _entranceCtrl,
        curve: const Interval(0.0, 0.75, curve: AppMotion.iosSpringCurve),
      ),
    );

    _logoFade = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _entranceCtrl,
        curve: const Interval(0.0, 0.6, curve: Curves.easeOut),
      ),
    );

    _textFade = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _entranceCtrl,
        curve: const Interval(0.35, 0.9, curve: Curves.easeOut),
      ),
    );

    _textSlide = Tween<Offset>(
      begin: const Offset(0, 0.08),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _entranceCtrl,
        curve: const Interval(0.35, 0.9, curve: AppMotion.iosSpringCurve),
      ),
    );

    _entranceCtrl.forward();

    // Staged status updates for fluid feedback
    _statusTimer1 = Timer(const Duration(milliseconds: 450), () {
      if (mounted) {
        setState(() => _statusText = 'Verifying Offline Storage & Cache...');
      }
    });

    _statusTimer2 = Timer(const Duration(milliseconds: 850), () {
      if (mounted) {
        setState(() => _statusText = 'Ready');
      }
    });

    _navigationTimer = Timer(const Duration(milliseconds: 1200), () {
      if (!mounted) return;
      final currentUser = ref.read(currentUserProvider);
      if (currentUser != null &&
          currentUser.isVerified &&
          !currentUser.profileCompleted) {
        context.go(AppRoutes.onboarding);
        return;
      }
      final pendingRoute = ref
          .read(platformNotificationServiceProvider)
          .consumePendingLaunchRoute();
      final launchRoute = ref.read(userPreferencesProvider).defaultLaunchRoute;
      final safeLaunchRoute = UserPreferences.validLaunchRoutes.contains(launchRoute)
          ? launchRoute
          : AppRoutes.discover;
      context.go(safeLaunchRoute);
      if (pendingRoute != null && pendingRoute != safeLaunchRoute) {
        context.push(pendingRoute);
      }
    });
  }

  @override
  void dispose() {
    _statusTimer1?.cancel();
    _statusTimer2?.cancel();
    _navigationTimer?.cancel();
    _entranceCtrl.dispose();
    _pulseCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final bgColor = theme.colorScheme.surface;
    final currentUser = ref.watch(currentUserProvider);
    final isPro = currentUser?.canUseSupporterEmblems ?? false;
    final primaryOrange = isPro ? const Color(0xFFF59E0B) : theme.colorScheme.primary;
    final secondaryAmber = isPro ? const Color(0xFFFBBF24) : theme.colorScheme.secondary;

    return Scaffold(
      backgroundColor: bgColor,
      body: Stack(
        fit: StackFit.expand,
        children: [
          // 1. Ambient Breathing Background Aura
          AnimatedBuilder(
            animation: _pulseCtrl,
            builder: (context, _) {
              final pulseVal = _pulseCtrl.value;
              final auraRadius = 180.0 + (pulseVal * 40.0);
              final auraAlpha = isDark ? (0.12 + (pulseVal * 0.08)) : (0.06 + (pulseVal * 0.04));

              return Center(
                child: Container(
                  width: auraRadius * 2,
                  height: auraRadius * 2,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [
                        primaryOrange.withValues(alpha: auraAlpha),
                        secondaryAmber.withValues(alpha: auraAlpha * 0.4),
                        Colors.transparent,
                      ],
                      stops: const [0.0, 0.45, 1.0],
                    ),
                  ),
                ),
              );
            },
          ),

          // 2. Central Branded Typography & Custom Geometric Emblem
          Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Official App Logo with Luminous Glow
                FadeTransition(
                  opacity: _logoFade,
                  child: ScaleTransition(
                    scale: _logoScale,
                    child: Container(
                      width: 96,
                      height: 96,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(24),
                        boxShadow: [
                          BoxShadow(
                            color: primaryOrange.withValues(alpha: 0.38),
                            blurRadius: 32,
                            offset: const Offset(0, 10),
                          ),
                        ],
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(24),
                        child: Image.asset(
                          AniBrandMark.assetPathFor(isPro: isPro),
                          width: 96,
                          height: 96,
                          fit: BoxFit.contain,
                        ),
                      ),
                    ),
                  ),
                ),

                const SizedBox(height: 28),

                // Branded Title & Subtitle
                FadeTransition(
                  opacity: _textFade,
                  child: SlideTransition(
                    position: _textSlide,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'AniTrack',
                          style: TextStyle(
                            fontSize: 30,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 2.5,
                            color: isDark ? Colors.white : const Color(0xFF0F172A),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'ANIME INTELLIGENCE & DISCOVERY',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 4.0,
                            color: isDark
                                ? Colors.white.withValues(alpha: 0.45)
                                : const Color(0xFF64748B),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),

          // 3. Bottom Modern 2px Progress Line & Status Text
          Positioned(
            left: 0,
            right: 0,
            bottom: 48,
            child: FadeTransition(
              opacity: _textFade,
              child: Center(
                child: SizedBox(
                  width: 200,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // High-definition slim 2px progress track
                      ClipRRect(
                        borderRadius: BorderRadius.circular(2),
                        child: Container(
                          height: 2,
                          width: 200,
                          color: isDark
                              ? Colors.white.withValues(alpha: 0.08)
                              : Colors.black.withValues(alpha: 0.06),
                          child: AnimatedBuilder(
                            animation: _pulseCtrl,
                            builder: (context, _) {
                              return Align(
                                alignment: Alignment(
                                  -1.0 + (_pulseCtrl.value * 2.0),
                                  0.0,
                                ),
                                child: Container(
                                  width: 60,
                                  height: 2,
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      colors: [
                                        Colors.transparent,
                                        primaryOrange,
                                        secondaryAmber,
                                        Colors.transparent,
                                      ],
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      AnimatedSwitcher(
                        duration: const Duration(milliseconds: 250),
                        child: Text(
                          _statusText,
                          key: ValueKey<String>(_statusText),
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                            color: isDark
                                ? Colors.white.withValues(alpha: 0.4)
                                : const Color(0xFF94A3B8),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
