import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/constants/app_spacing.dart';
import 'package:anitrack/core/l10n/app_locale.dart';
import 'package:anitrack/core/router/routes.dart';
import 'package:anitrack/features/auth/providers/auth_state_provider.dart';
import 'package:anitrack/features/auth/utils/auth_validators.dart';
import 'package:anitrack/features/auth/widgets/auth_feedback_widgets.dart';
import 'package:anitrack/shared/design_system/design_system.dart';
import 'package:anitrack/shared/widgets/glass_container.dart';

class VerifyEmailScreen extends ConsumerStatefulWidget {
  final bool autoSendOnOpen;
  final bool initialSent;

  const VerifyEmailScreen({
    super.key,
    this.autoSendOnOpen = false,
    this.initialSent = false,
  });

  @override
  ConsumerState<VerifyEmailScreen> createState() => _VerifyEmailScreenState();
}

class _VerifyEmailScreenState extends ConsumerState<VerifyEmailScreen> {
  final _formKey = GlobalKey<FormState>();
  final _otpController = TextEditingController();

  bool _isVerifying = false;
  bool _isResending = false;
  bool _hasSentInitialOtp = false;
  String? _errorMessage;
  String? _warningNotice;
  int _cooldownSeconds = 0;
  Timer? _cooldownTimer;

  @override
  void initState() {
    super.initState();
    if (widget.initialSent) {
      _hasSentInitialOtp = true;
      _startCooldown(60, notify: false);
    } else if (widget.autoSendOnOpen) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _resendOtp());
    }
  }

  @override
  void dispose() {
    _cooldownTimer?.cancel();
    _otpController.dispose();
    super.dispose();
  }

  void _startCooldown(int seconds, {bool notify = true}) {
    _cooldownTimer?.cancel();
    if (seconds <= 0) {
      if (notify) {
        setState(() => _cooldownSeconds = 0);
      } else {
        _cooldownSeconds = 0;
      }
      return;
    }
    if (notify) {
      setState(() => _cooldownSeconds = seconds);
    } else {
      _cooldownSeconds = seconds;
    }
    _cooldownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_cooldownSeconds <= 1) {
        timer.cancel();
        setState(() => _cooldownSeconds = 0);
      } else {
        setState(() => _cooldownSeconds -= 1);
      }
    });
  }

  Future<void> _verify() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _isVerifying = true;
      _errorMessage = null;
    });

    final result = await ref
        .read(authStateProvider.notifier)
        .verifyEmailOtp(_otpController.text.trim());

    if (!mounted) return;
    setState(() => _isVerifying = false);

    if (result.ok) {
      InAppNotification.success(context, context.l10n.authEmailVerifiedSuccess);
      final user = ref.read(currentUserProvider);
      if (user != null && !user.profileCompleted) {
        context.go(AppRoutes.onboarding);
      } else if (context.canPop()) {
        context.pop(true);
      } else {
        context.go(AppRoutes.discover);
      }
    } else {
      setState(() => _errorMessage = result.error ?? 'Invalid verification code.');
    }
  }

  Future<void> _resendOtp() async {
    if (_isResending || _cooldownSeconds > 0) return;
    setState(() {
      _isResending = true;
      _errorMessage = null;
    });

    final result = await ref.read(authStateProvider.notifier).sendEmailOtp();
    if (!mounted) return;
    setState(() => _isResending = false);

    if (result.ok) {
      final waitSec = (result.cooldownSeconds ?? 60) < 60
          ? 60
          : (result.cooldownSeconds ?? 60);
      setState(() => _hasSentInitialOtp = true);
      _startCooldown(waitSec);
      if (result.deliveryStatus == 'simulated') {
        final simNotice = result.message ??
            'Email SMTP is not configured — code logged in dev console.';
        setState(() => _warningNotice = simNotice);
        InAppNotification.warning(context, simNotice);
      } else {
        setState(() => _warningNotice = null);
        InAppNotification.success(context, context.l10n.authCodeSentToast);
      }
    } else {
      if (result.cooldownSeconds != null && result.cooldownSeconds! > 0) {
        final waitSec = result.cooldownSeconds! < 60 ? 60 : result.cooldownSeconds!;
        setState(() => _hasSentInitialOtp = true);
        _startCooldown(waitSec);
      }
      setState(() => _errorMessage = result.error);
      InAppNotification.error(
        context,
        result.error ?? 'Failed to send verification email.',
      );
    }
  }

  void _skipForNow() {
    if (context.canPop()) {
      context.pop(false);
    } else {
      context.go(AppRoutes.discover);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final user = ref.watch(currentUserProvider);

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Symbols.arrow_back),
          tooltip: l10n.back,
          onPressed: _skipForNow,
        ),
        title: Text(l10n.authVerifyEmailTitle),
      ),
      body: Align(
        alignment: Alignment.topCenter,
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg, vertical: AppSpacing.xl),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: AppDimensions.authCardMaxWidth),
            child: GlassContainer(
              padding: const EdgeInsets.all(AppSpacing.xl),
              child: Form(
                key: _formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: colorScheme.primary.withValues(alpha: 0.15),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: colorScheme.primary.withValues(alpha: 0.3),
                            width: 1,
                          ),
                        ),
                        child: Icon(
                          Symbols.mark_email_read,
                          size: 36,
                          color: colorScheme.primary,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      l10n.authCheckInbox,
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      user != null
                          ? l10n.authEnterSixDigitEmail(user.email)
                          : l10n.authEnterSixDigitGeneric,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                        fontSize: 12,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 16),
                    if (_warningNotice != null) ...[
                      AuthWarningBanner(
                        tone: AuthBannerTone.warning,
                        message: _warningNotice!,
                      ),
                      const SizedBox(height: 12),
                    ] else ...[
                      const AuthWarningBanner(
                        tone: AuthBannerTone.info,
                        message:
                            'Codes expire after 10 minutes. Check your spam folder or wait 60 seconds to resend.',
                      ),
                      const SizedBox(height: 12),
                    ],

                    if (_errorMessage != null) ...[
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: colorScheme.errorContainer.withValues(alpha: 0.3),
                          borderRadius: AniSurfaceStyle.panelBorderRadiusOf(context),
                          border: Border.all(
                            color: colorScheme.error.withValues(alpha: 0.4),
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(Symbols.error, color: colorScheme.error, size: 18),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                _errorMessage!,
                                style: TextStyle(color: colorScheme.error, fontSize: 12),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],

                    AniTextField(
                      controller: _otpController,
                      labelText: l10n.authSixDigitVerificationCode,
                      hintText: '123456',
                      prefixIcon: Symbols.pin,
                      keyboardType: TextInputType.number,
                      autofocus: true,
                      onSubmitted: (_) {
                        if (!_isVerifying) _verify();
                      },
                      validator: (val) => AuthValidators.validateOtpCode(
                        val,
                        l10n.authSixDigitVerificationCode,
                      ),
                    ),
                    const SizedBox(height: 24),

                    AniButton.primary(
                      label: l10n.authVerifyEmailTitle,
                      icon: Symbols.verified,
                      isLoading: _isVerifying,
                      size: AniButtonSize.large,
                      isFullWidth: true,
                      onPressed: _isVerifying ? null : _verify,
                    ),
                    const SizedBox(height: 12),

                    Tooltip(
                      message: _cooldownSeconds > 0
                          ? 'Please wait $_cooldownSeconds seconds before requesting another verification code.'
                          : 'Send a 6-digit verification code to your email address',
                      child: AniButton.tonal(
                        label: !_hasSentInitialOtp
                            ? 'Send Verification Code'
                            : (_cooldownSeconds > 0
                                ? l10n.authResendInSeconds(_cooldownSeconds)
                                : l10n.authResendCode),
                        icon: _hasSentInitialOtp ? Symbols.refresh : Symbols.send,
                        isLoading: _isResending,
                        size: AniButtonSize.medium,
                        isFullWidth: true,
                        onPressed: (_isResending || _cooldownSeconds > 0) ? null : _resendOtp,
                      ),
                    ),
                    const SizedBox(height: 8),

                    Center(
                      child: AniButton.ghost(
                        size: AniButtonSize.small,
                        label: l10n.authVerifyLater,
                        onPressed: _skipForNow,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
