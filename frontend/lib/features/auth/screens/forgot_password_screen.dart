import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/constants/app_spacing.dart';
import 'package:anitrack/core/l10n/app_locale.dart';
import 'package:anitrack/core/router/routes.dart';
import 'package:anitrack/core/theme/app_transitions.dart';
import 'package:anitrack/features/auth/providers/auth_state_provider.dart';
import 'package:anitrack/features/auth/utils/auth_validators.dart';
import 'package:anitrack/features/auth/widgets/auth_feedback_widgets.dart';
import 'package:anitrack/shared/design_system/design_system.dart';
import 'package:anitrack/shared/widgets/glass_container.dart';

class ForgotPasswordScreen extends ConsumerStatefulWidget {
  final String? initialEmail;

  const ForgotPasswordScreen({super.key, this.initialEmail});

  @override
  ConsumerState<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends ConsumerState<ForgotPasswordScreen> {
  final _requestFormKey = GlobalKey<FormState>();
  final _resetFormKey = GlobalKey<FormState>();

  late final TextEditingController _emailController;
  final _codeController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  bool _codeSent = false;
  bool _hasSentInitialOtp = false;
  bool _isLoading = false;
  String? _errorMessage;

  int _cooldownSeconds = 0;
  Timer? _cooldownTimer;

  @override
  void initState() {
    super.initState();
    final initial = widget.initialEmail?.trim();
    final loggedInEmail = ref.read(currentUserProvider)?.email;
    _emailController = TextEditingController(
      text: (initial != null && initial.isNotEmpty)
          ? initial
          : (loggedInEmail ?? ''),
    );
  }

  void _handleClose(BuildContext context) {
    if (context.canPop()) {
      context.pop();
      return;
    }
    final isSignedIn = ref.read(isAuthenticatedProvider);
    context.go(isSignedIn ? AppRoutes.profile : AppRoutes.login);
  }

  @override
  void dispose() {
    _cooldownTimer?.cancel();
    _emailController.dispose();
    _codeController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  void _startCooldown(int seconds) {
    _cooldownTimer?.cancel();
    if (seconds <= 0) {
      setState(() => _cooldownSeconds = 0);
      return;
    }
    setState(() => _cooldownSeconds = seconds);
    _cooldownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_cooldownSeconds <= 1) {
        timer.cancel();
        setState(() => _cooldownSeconds = 0);
      } else {
        setState(() => _cooldownSeconds--);
      }
    });
  }

  Future<void> _handleRequestCode() async {
    if (!_requestFormKey.currentState!.validate()) return;
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    final email = _emailController.text.trim();
    final res = await ref.read(authStateProvider.notifier).requestPasswordReset(email);

    if (!mounted) return;
    setState(() => _isLoading = false);

    if (res.ok) {
      final waitSec = (res.cooldownSeconds ?? 60) < 60
          ? 60
          : (res.cooldownSeconds ?? 60);
      setState(() {
        _codeSent = true;
        _hasSentInitialOtp = true;
      });
      _startCooldown(waitSec);
      if (res.deliveryStatus == 'simulated') {
        InAppNotification.warning(
          context,
          res.message ?? 'SMTP not configured — password reset code logged in dev mode.',
        );
      } else {
        InAppNotification.info(
          context,
          res.message ?? 'Password reset code has been sent.',
        );
      }
    } else {
      setState(() => _errorMessage = res.error);
      InAppNotification.error(
        context,
        res.error ?? 'Failed to send password reset code.',
      );
      if (res.cooldownSeconds != null && res.cooldownSeconds! > 0) {
        final waitSec = res.cooldownSeconds! < 60 ? 60 : res.cooldownSeconds!;
        setState(() => _hasSentInitialOtp = true);
        _startCooldown(waitSec);
      }
    }
  }

  Future<void> _handleConfirmReset() async {
    if (!_resetFormKey.currentState!.validate()) return;
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    final email = _emailController.text.trim();
    final code = _codeController.text.trim();
    final password = _passwordController.text;

    final res = await ref.read(authStateProvider.notifier).confirmPasswordReset(
          email: email,
          code: code,
          newPassword: password,
        );

    if (!mounted) return;
    setState(() => _isLoading = false);

    if (res.ok) {
      InAppNotification.success(
        context,
        'Password reset successfully. Please sign in with your new password.',
      );
      context.go(AppRoutes.login);
    } else {
      setState(() => _errorMessage = res.error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isSignedIn = ref.watch(isAuthenticatedProvider);

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Symbols.arrow_back),
          tooltip: l10n.back,
          onPressed: () => _handleClose(context),
        ),
        title: Text(l10n.authResetPasswordTitle),
      ),
      body: LayoutBuilder(
          builder: (context, constraints) {
            return SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.lg,
                vertical: AppSpacing.xl,
              ),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: (constraints.maxHeight - AppSpacing.xl * 2).clamp(0.0, double.infinity),
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: AppDimensions.authCardMaxWidth),
                    child: GlassContainer(
                      padding: const EdgeInsets.all(AppSpacing.xl),
                      borderRadius: AppRadius.cardRadius,
                      child: AniContentSwitcher(
                        duration: AppMotion.tabDuration,
                        child: _codeSent
                            ? _buildResetForm(theme, colorScheme, isSignedIn)
                            : _buildRequestForm(theme, colorScheme, isSignedIn),
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      );
  }

  Widget _buildRequestForm(
    ThemeData theme,
    ColorScheme colorScheme,
    bool isSignedIn,
  ) {
    final l10n = context.l10n;
    return Form(
      key: _requestFormKey,
      child: Column(
        key: const ValueKey('request_form'),
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Center(
            child: AniBrandMark(
              iconSize: 64,
              padding: 0,
            ),
          ),
          const SizedBox(height: 18),
          Text(
            l10n.authForgotPasswordHeading,
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.bold,
              letterSpacing: -0.2,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 6),
          Text(
            l10n.authForgotPasswordDesc,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: colorScheme.onSurfaceVariant,
              fontSize: 12,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 18),
          const AuthWarningBanner(
            tone: AuthBannerTone.info,
            message:
                'Reset codes expire after 10 minutes. Wait 60 seconds between resend requests.',
          ),
          const SizedBox(height: 16),
          if (_errorMessage != null) ...[
            _buildErrorBanner(colorScheme, _errorMessage!),
            const SizedBox(height: 16),
          ],
          AniTextField(
            controller: _emailController,
            labelText: l10n.authEmailAddress,
            hintText: 'otaku@example.com',
            prefixIcon: Symbols.mail,
            keyboardType: TextInputType.emailAddress,
            suffix: const FieldRuleTooltipIcon(
              message:
                  'Enter the verified email address registered to your account.',
            ),
            onSubmitted: (_) =>
                (_isLoading || _cooldownSeconds > 0) ? null : _handleRequestCode(),
            validator: (val) => AuthValidators.validateEmail(val, l10n),
          ),
          const SizedBox(height: 24),
          Tooltip(
            message: _cooldownSeconds > 0
                ? 'Please wait $_cooldownSeconds seconds before requesting another reset code.'
                : 'Send a 6-digit password reset code to your email',
            child: AniButton.primary(
              label: _cooldownSeconds > 0
                  ? l10n.authWaitSeconds(_cooldownSeconds)
                  : l10n.authSendResetCode,
              icon: Symbols.send,
              isLoading: _isLoading,
              size: AniButtonSize.large,
              isFullWidth: true,
              onPressed:
                  (_isLoading || _cooldownSeconds > 0) ? null : _handleRequestCode,
            ),
          ),
          if (_hasSentInitialOtp) ...[
            const SizedBox(height: 10),
            AniButton.tonal(
              label: 'Enter 6-Digit Reset OTP',
              icon: Symbols.pin,
              size: AniButtonSize.medium,
              isFullWidth: true,
              onPressed: () {
                setState(() {
                  _codeSent = true;
                  _errorMessage = null;
                });
              },
            ),
          ],
          const SizedBox(height: 16),
          AniButton.ghost(
            label: isSignedIn ? l10n.back : l10n.authBackToSignIn,
            icon: Symbols.arrow_back,
            size: AniButtonSize.medium,
            onPressed: () => _handleClose(context),
          ),
        ],
      ),
    );
  }

  Widget _buildResetForm(
    ThemeData theme,
    ColorScheme colorScheme,
    bool isSignedIn,
  ) {
    final l10n = context.l10n;
    return Form(
      key: _resetFormKey,
      child: Column(
        key: const ValueKey('reset_form'),
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: colorScheme.primary.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Symbols.lock_reset,
                size: 32,
                color: colorScheme.primary,
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            l10n.authCreateNewPassword,
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.bold,
              letterSpacing: -0.2,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 6),
          Text(
            l10n.authCodeSentTo(_emailController.text.trim()),
            style: theme.textTheme.bodyMedium?.copyWith(
              color: colorScheme.onSurfaceVariant,
              fontSize: 12,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 16),
          const AuthWarningBanner(
            tone: AuthBannerTone.warning,
            message:
                'Resetting your password will immediately sign out all active sessions on every device.',
          ),
          const SizedBox(height: 16),
          if (_errorMessage != null) ...[
            _buildErrorBanner(colorScheme, _errorMessage!),
            const SizedBox(height: 16),
          ],
          AniTextField(
            controller: _codeController,
            labelText: l10n.authSixDigitResetCode,
            hintText: '123456',
            prefixIcon: Symbols.pin,
            keyboardType: TextInputType.number,
            validator: (val) =>
                AuthValidators.validateOtpCode(val, l10n.authSixDigitResetCode),
          ),
          const SizedBox(height: 14),
          AniTextField(
            controller: _passwordController,
            labelText: l10n.authNewPassword,
            hintText: l10n.authPasswordMinHint,
            prefixIcon: Symbols.lock,
            isPassword: true,
            suffix: const FieldRuleTooltipIcon(
              message: AuthValidators.passwordRuleHint,
            ),
            validator: (val) => AuthValidators.validatePassword(val, l10n),
          ),
          const SizedBox(height: 14),
          AniTextField(
            controller: _confirmPasswordController,
            labelText: l10n.authConfirmPassword,
            hintText: l10n.authConfirmPassword,
            prefixIcon: Symbols.check_circle,
            isPassword: true,
            onSubmitted: (_) => _isLoading ? null : _handleConfirmReset(),
            validator: (val) {
              if (val == null || val.isEmpty) return l10n.authConfirmPassword;
              if (val != _passwordController.text) return l10n.authPasswordsMismatch;
              return null;
            },
          ),
          const SizedBox(height: 10),
          PasswordRequirementsChecklist(
            controller: _passwordController,
            confirmController: _confirmPasswordController,
          ),
          const SizedBox(height: 22),
          AniButton.primary(
            label: l10n.authResetPasswordTitle,
            icon: Symbols.check,
            isLoading: _isLoading,
            size: AniButtonSize.large,
            isFullWidth: true,
            onPressed: _isLoading ? null : _handleConfirmReset,
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Tooltip(
                message: _cooldownSeconds > 0
                    ? 'Please wait $_cooldownSeconds seconds before requesting another reset code.'
                    : 'Request a fresh 6-digit password reset code',
                child: TextButton(
                  onPressed: _cooldownSeconds > 0 || _isLoading ? null : _handleRequestCode,
                  child: Text(
                    _cooldownSeconds > 0 ? l10n.authResendInSeconds(_cooldownSeconds) : l10n.authResendCode,
                    style: TextStyle(fontSize: 12, color: colorScheme.primary),
                  ),
                ),
              ),
              TextButton(
                onPressed: () {
                  setState(() {
                    _codeSent = false;
                    _errorMessage = null;
                  });
                },
                child: Text(
                  l10n.authChangeEmail,
                  style: TextStyle(fontSize: 12, color: colorScheme.onSurfaceVariant),
                ),
              ),
            ],
          ),
          if (isSignedIn) ...[
            const SizedBox(height: 8),
            AniButton.ghost(
              label: l10n.back,
              icon: Symbols.close,
              size: AniButtonSize.small,
              onPressed: () => _handleClose(context),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildErrorBanner(ColorScheme colorScheme, String message) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: colorScheme.errorContainer.withValues(alpha: 0.3),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: colorScheme.error.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          Icon(Symbols.error, color: colorScheme.error, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: TextStyle(color: colorScheme.error, fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }
}
