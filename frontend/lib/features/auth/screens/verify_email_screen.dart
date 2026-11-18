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

class VerifyEmailScreen extends ConsumerStatefulWidget {
  final bool autoSendOnOpen;

  const VerifyEmailScreen({super.key, this.autoSendOnOpen = false});

  @override
  ConsumerState<VerifyEmailScreen> createState() => _VerifyEmailScreenState();
}

class _VerifyEmailScreenState extends ConsumerState<VerifyEmailScreen> {
  final _formKey = GlobalKey<FormState>();
  final _otpController = TextEditingController();

  bool _isVerifying = false;
  bool _isResending = false;
  String? _errorMessage;
  int _cooldownSeconds = 0;
  Timer? _cooldownTimer;

  @override
  void initState() {
    super.initState();
    if (widget.autoSendOnOpen) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _resendOtp());
    } else {
      _startCooldown(60);
    }
  }

  @override
  void dispose() {
    _cooldownTimer?.cancel();
    _otpController.dispose();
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
      AniToast.success(context, 'Email verified successfully');
      if (Navigator.of(context).canPop()) {
        Navigator.of(context).pop(true);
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
      _startCooldown(result.cooldownSeconds ?? 60);
      AniToast.success(context, 'Verification code sent to your email');
    } else {
      if (result.cooldownSeconds != null && result.cooldownSeconds! > 0) {
        _startCooldown(result.cooldownSeconds!);
      }
      setState(() => _errorMessage = result.error);
    }
  }

  void _skipForNow() {
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop(false);
    } else {
      context.go(AppRoutes.discover);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final user = ref.watch(currentUserProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Verify Email'),
      ),
      body: Align(
        alignment: Alignment.topCenter,
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg, vertical: AppSpacing.xl),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: AppDimensions.authCardMaxWidth),
            child: GlassContainer(
              padding: const EdgeInsets.all(AppSpacing.xl),
              borderRadius: AppRadius.cardRadius,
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
                      'Check Your Inbox',
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      user != null
                          ? 'Enter the 6-digit verification code sent to ${user.email}.'
                          : 'Enter the 6-digit verification code sent to your email.',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                        fontSize: 12,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 24),

                    if (_errorMessage != null) ...[
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: colorScheme.errorContainer.withValues(alpha: 0.3),
                          borderRadius: BorderRadius.circular(10),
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
                      labelText: '6-Digit Verification Code',
                      hintText: '123456',
                      prefixIcon: Symbols.pin,
                      keyboardType: TextInputType.number,
                      autofocus: true,
                      onSubmitted: (_) {
                        if (!_isVerifying) _verify();
                      },
                      validator: (val) {
                        final cleaned = val?.trim() ?? '';
                        if (!RegExp(r'^\d{6}$').hasMatch(cleaned)) {
                          return 'Enter the 6-digit numeric code';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 24),

                    AniButton.primary(
                      label: 'Verify Email',
                      icon: Symbols.verified,
                      isLoading: _isVerifying,
                      size: AniButtonSize.large,
                      isFullWidth: true,
                      onPressed: _isVerifying ? null : _verify,
                    ),
                    const SizedBox(height: 12),

                    AniButton.tonal(
                      label: _cooldownSeconds > 0
                          ? 'Resend Code (${_cooldownSeconds}s)'
                          : 'Resend Code',
                      icon: Symbols.refresh,
                      isLoading: _isResending,
                      size: AniButtonSize.medium,
                      isFullWidth: true,
                      onPressed: (_isResending || _cooldownSeconds > 0) ? null : _resendOtp,
                    ),
                    const SizedBox(height: 8),

                    Center(
                      child: AniButton.ghost(
                        size: AniButtonSize.small,
                        label: 'Verify Later',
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
