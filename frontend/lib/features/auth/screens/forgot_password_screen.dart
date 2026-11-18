import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/constants/app_spacing.dart';
import 'package:anitrack/core/router/routes.dart';
import 'package:anitrack/features/auth/providers/auth_state_provider.dart';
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
  bool _isLoading = false;
  String? _errorMessage;

  int _cooldownSeconds = 0;
  Timer? _cooldownTimer;

  @override
  void initState() {
    super.initState();
    _emailController = TextEditingController(text: widget.initialEmail ?? '');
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
      setState(() => _codeSent = true);
      _startCooldown(res.cooldownSeconds ?? 60);
      AniToast.info(context, res.message ?? 'Password reset code has been sent.');
    } else {
      setState(() => _errorMessage = res.error);
      if (res.cooldownSeconds != null && res.cooldownSeconds! > 0) {
        _startCooldown(res.cooldownSeconds!);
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
      AniToast.success(context, 'Password reset successfully. Please sign in with your new password.');
      context.go(AppRoutes.login);
    } else {
      setState(() => _errorMessage = res.error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Reset Password'),
      ),
      body: DecoratedBox(
        decoration: BoxDecoration(
          color: theme.scaffoldBackgroundColor,
          gradient: RadialGradient(
            center: const Alignment(0, -0.2),
            radius: 0.95,
            colors: [
              colorScheme.primary.withValues(alpha: 0.08),
              theme.scaffoldBackgroundColor,
            ],
            stops: const [0.0, 1.0],
          ),
        ),
        child: LayoutBuilder(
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
                child: IntrinsicHeight(
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: AppDimensions.authCardMaxWidth),
                      child: GlassContainer(
                        padding: const EdgeInsets.all(AppSpacing.xl),
                        borderRadius: AppRadius.cardRadius,
                        child: AnimatedSwitcher(
                          duration: const Duration(milliseconds: 250),
                          child: _codeSent ? _buildResetForm(theme, colorScheme) : _buildRequestForm(theme, colorScheme),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildRequestForm(ThemeData theme, ColorScheme colorScheme) {
    return Form(
      key: _requestFormKey,
      child: Column(
        key: const ValueKey('request_form'),
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Center(
            child: AniBrandMark(
              iconSize: 36,
              padding: 13,
            ),
          ),
          const SizedBox(height: 18),
          Text(
            'Forgot Password',
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.bold,
              letterSpacing: -0.2,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 6),
          Text(
            'Enter your registered email address and we will send you a 6-digit code to reset your password.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: colorScheme.onSurfaceVariant,
              fontSize: 12,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 24),
          if (_errorMessage != null) ...[
            _buildErrorBanner(colorScheme, _errorMessage!),
            const SizedBox(height: 16),
          ],
          AniTextField(
            controller: _emailController,
            labelText: 'Email Address',
            hintText: 'otaku@example.com',
            prefixIcon: Symbols.mail,
            keyboardType: TextInputType.emailAddress,
            validator: (val) {
              if (val == null || val.trim().isEmpty) return 'Please enter your email';
              if (!val.contains('@')) return 'Enter a valid email address';
              return null;
            },
          ),
          const SizedBox(height: 24),
          AniButton.primary(
            label: _cooldownSeconds > 0 ? 'Wait ${_cooldownSeconds}s' : 'Send Reset Code',
            icon: Symbols.send,
            isLoading: _isLoading,
            size: AniButtonSize.large,
            isFullWidth: true,
            onPressed: (_isLoading || _cooldownSeconds > 0) ? null : _handleRequestCode,
          ),
          const SizedBox(height: 16),
          AniButton.ghost(
            label: 'Back to Sign In',
            icon: Symbols.arrow_back,
            size: AniButtonSize.medium,
            onPressed: () => context.go(AppRoutes.login),
          ),
        ],
      ),
    );
  }

  Widget _buildResetForm(ThemeData theme, ColorScheme colorScheme) {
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
            'Create New Password',
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.bold,
              letterSpacing: -0.2,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 6),
          Text(
            'We sent a verification code to ${_emailController.text.trim()}.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: colorScheme.onSurfaceVariant,
              fontSize: 12,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 20),
          if (_errorMessage != null) ...[
            _buildErrorBanner(colorScheme, _errorMessage!),
            const SizedBox(height: 16),
          ],
          AniTextField(
            controller: _codeController,
            labelText: '6-Digit Reset Code',
            hintText: '123456',
            prefixIcon: Symbols.pin,
            keyboardType: TextInputType.number,
            validator: (val) {
              if (val == null || val.trim().isEmpty) return 'Enter the 6-digit code';
              if (val.trim().length != 6) return 'Code must be exactly 6 digits';
              return null;
            },
          ),
          const SizedBox(height: 14),
          AniTextField(
            controller: _passwordController,
            labelText: 'New Password',
            hintText: 'At least 8 characters',
            prefixIcon: Symbols.lock,
            isPassword: true,
            validator: (val) {
              if (val == null || val.isEmpty) return 'Please enter a new password';
              if (val.length < 8) return 'Password must be at least 8 characters';
              return null;
            },
          ),
          const SizedBox(height: 14),
          AniTextField(
            controller: _confirmPasswordController,
            labelText: 'Confirm Password',
            hintText: 'Re-enter your new password',
            prefixIcon: Symbols.check_circle,
            isPassword: true,
            validator: (val) {
              if (val == null || val.isEmpty) return 'Please confirm your new password';
              if (val != _passwordController.text) return 'Passwords do not match';
              return null;
            },
          ),
          const SizedBox(height: 22),
          AniButton.primary(
            label: 'Reset Password',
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
              TextButton(
                onPressed: _cooldownSeconds > 0 || _isLoading ? null : _handleRequestCode,
                child: Text(
                  _cooldownSeconds > 0 ? 'Resend in ${_cooldownSeconds}s' : 'Resend Code',
                  style: TextStyle(fontSize: 12, color: colorScheme.primary),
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
                  'Change Email',
                  style: TextStyle(fontSize: 12, color: colorScheme.onSurfaceVariant),
                ),
              ),
            ],
          ),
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
