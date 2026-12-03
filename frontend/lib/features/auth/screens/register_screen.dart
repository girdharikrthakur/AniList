import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/constants/app_constants.dart';
import 'package:anitrack/core/constants/app_spacing.dart';
import 'package:anitrack/core/l10n/app_locale.dart';
import 'package:anitrack/core/router/routes.dart';
import 'package:anitrack/features/auth/providers/auth_state_provider.dart';
import 'package:anitrack/features/auth/utils/auth_validators.dart';
import 'package:anitrack/features/auth/widgets/auth_feedback_widgets.dart';
import 'package:anitrack/shared/design_system/design_system.dart';
import 'package:anitrack/shared/widgets/glass_container.dart';

enum FieldAvailability {
  idle,
  checking,
  available,
  unavailable,
  invalid,
}

class RegisterScreen extends ConsumerStatefulWidget {
  const RegisterScreen({super.key});

  @override
  ConsumerState<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends ConsumerState<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _usernameController = TextEditingController();
  final _passwordController = TextEditingController();

  FieldAvailability _emailStatus = FieldAvailability.idle;
  String? _emailMessage;
  Timer? _emailDebounce;
  CancelToken? _emailCancelToken;

  FieldAvailability _usernameStatus = FieldAvailability.idle;
  String? _usernameMessage;
  Timer? _usernameDebounce;
  CancelToken? _usernameCancelToken;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        ref.read(authStateProvider.notifier).clearError();
      }
    });
    _emailController.addListener(_onEmailChanged);
    _usernameController.addListener(_onUsernameChanged);
  }

  @override
  void dispose() {
    _emailDebounce?.cancel();
    _emailCancelToken?.cancel();
    _usernameDebounce?.cancel();
    _usernameCancelToken?.cancel();
    _emailController.removeListener(_onEmailChanged);
    _usernameController.removeListener(_onUsernameChanged);
    _emailController.dispose();
    _usernameController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  void _onEmailChanged() {
    final text = _emailController.text.trim();
    _emailDebounce?.cancel();
    _emailCancelToken?.cancel();

    if (text.isEmpty) {
      if (_emailStatus != FieldAvailability.idle) {
        setState(() {
          _emailStatus = FieldAvailability.idle;
          _emailMessage = null;
        });
      }
      return;
    }

    if (!text.contains('@') || text.length < 5 || !text.contains('.')) {
      if (_emailStatus != FieldAvailability.idle) {
        setState(() {
          _emailStatus = FieldAvailability.idle;
          _emailMessage = null;
        });
      }
      return;
    }

    setState(() {
      _emailStatus = FieldAvailability.checking;
      _emailMessage = null;
    });

    _emailDebounce = Timer(const Duration(milliseconds: 500), () async {
      final token = CancelToken();
      _emailCancelToken = token;
      final res = await ref.read(authStateProvider.notifier).checkEmailAvailability(
        text,
        cancelToken: token,
      );

      if (!token.isCancelled && mounted && _emailController.text.trim() == text) {
        setState(() {
          _emailStatus = res.available ? FieldAvailability.available : FieldAvailability.unavailable;
          _emailMessage = res.message;
        });
      }
    });
  }

  void _onUsernameChanged() {
    final text = _usernameController.text.trim();
    _usernameDebounce?.cancel();
    _usernameCancelToken?.cancel();

    if (text.isEmpty) {
      if (_usernameStatus != FieldAvailability.idle) {
        setState(() {
          _usernameStatus = FieldAvailability.idle;
          _usernameMessage = null;
        });
      }
      return;
    }

    if (text.length < 3) {
      setState(() {
        _usernameStatus = FieldAvailability.invalid;
        _usernameMessage = context.l10n.authUsernameMinLength;
      });
      return;
    }

    if (text.length > 50 || text.contains(RegExp(r'\s'))) {
      setState(() {
        _usernameStatus = FieldAvailability.invalid;
        _usernameMessage = context.l10n.authUsernameInvalidChars;
      });
      return;
    }

    if (!AuthValidators.isValidUsernameFormat(text)) {
      setState(() {
        _usernameStatus = FieldAvailability.invalid;
        _usernameMessage =
            'Username can only contain letters, numbers, underscores, periods, and hyphens';
      });
      return;
    }

    setState(() {
      _usernameStatus = FieldAvailability.checking;
      _usernameMessage = null;
    });

    _usernameDebounce = Timer(const Duration(milliseconds: 500), () async {
      final token = CancelToken();
      _usernameCancelToken = token;
      final res = await ref.read(authStateProvider.notifier).checkUsernameAvailability(
        text,
        cancelToken: token,
      );

      if (!token.isCancelled && mounted && _usernameController.text.trim() == text) {
        setState(() {
          _usernameStatus = res.available ? FieldAvailability.available : FieldAvailability.unavailable;
          _usernameMessage = res.message;
        });
      }
    });
  }

  Widget? _buildStatusSuffix(
    FieldAvailability status,
    ColorScheme colorScheme, {
    required String idleRuleHint,
  }) {
    switch (status) {
      case FieldAvailability.checking:
        return Tooltip(
          message: 'Checking availability...',
          child: Padding(
            padding: const EdgeInsets.only(right: 8),
            child: SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(
                strokeWidth: 1.8,
                color: colorScheme.primary,
              ),
            ),
          ),
        );
      case FieldAvailability.available:
        return Tooltip(
          message: 'Available',
          child: Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Icon(Symbols.check_circle, size: 16, color: colorScheme.primary),
          ),
        );
      case FieldAvailability.unavailable:
      case FieldAvailability.invalid:
        return Tooltip(
          message: status == FieldAvailability.invalid
              ? idleRuleHint
              : 'Already in use. Try a different value.',
          child: Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Icon(Symbols.warning, size: 16, color: colorScheme.error),
          ),
        );
      case FieldAvailability.idle:
        return FieldRuleTooltipIcon(message: idleRuleHint);
    }
  }

  Future<void> _submit() async {
    if (ref.read(authStateProvider) is AuthLoading) return;
    if (_usernameStatus == FieldAvailability.unavailable ||
        _usernameStatus == FieldAvailability.invalid) {
      InAppNotification.error(
        context,
        _usernameMessage ?? context.l10n.authUsernameTaken,
      );
      return;
    }
    if (_emailStatus == FieldAvailability.unavailable ||
        _emailStatus == FieldAvailability.invalid) {
      InAppNotification.error(
        context,
        _emailMessage ?? context.l10n.authEmailRegistered,
      );
      return;
    }
    if (!_formKey.currentState!.validate()) return;

    final result = await ref.read(authStateProvider.notifier).registerWithDelivery(
      _emailController.text,
      _usernameController.text,
      _passwordController.text,
    );

    if (result.ok && mounted) {
      if (result.deliveryStatus == 'failed') {
        InAppNotification.warning(
          context,
          result.deliveryMessage ??
              'Account created, but verification email could not be sent right now. Retry below.',
        );
      } else if (result.deliveryStatus == 'simulated') {
        InAppNotification.warning(
          context,
          result.deliveryMessage ??
              'Account created. Email delivery is in dev simulation mode.',
        );
      } else {
        InAppNotification.success(context, context.l10n.authAccountCreated);
      }
      final targetRoute = result.deliveryStatus == 'failed'
          ? AppRoutes.verifyEmail
          : '${AppRoutes.verifyEmail}?sent=1';
      context.pushReplacement(targetRoute);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final authState = ref.watch(authStateProvider);
    final isLoading = authState is AuthLoading;
    final errorMessage = authState is Unauthenticated ? authState.error : null;

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.authCreateAccount),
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
                        child: Form(
                          key: _formKey,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                            // App Brand Mark & Heading
                            const Center(
                              child: AniBrandMark(
                                iconSize: 64,
                                padding: 0,
                              ),
                            ),
                            const SizedBox(height: 18),
                            Text(
                              l10n.authJoinApp(AppConstants.appName),
                              style: theme.textTheme.headlineSmall?.copyWith(
                                fontWeight: FontWeight.bold,
                                letterSpacing: -0.2,
                              ),
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 6),
                            Text(
                              l10n.authRegisterSubtitle,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: colorScheme.onSurfaceVariant,
                                fontSize: 12,
                              ),
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 24),

                    if (errorMessage != null) ...[
                      Container(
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
                                errorMessage,
                                style: TextStyle(color: colorScheme.error, fontSize: 12),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],

                    // Email
                    AniTextField(
                      controller: _emailController,
                      labelText: l10n.authEmailAddress,
                      hintText: 'otaku@example.com',
                      prefixIcon: Symbols.mail,
                      suffix: _buildStatusSuffix(
                        _emailStatus,
                        colorScheme,
                        idleRuleHint:
                            'Enter a valid email address. A 6-digit verification code will be sent after signup.',
                      ),
                      keyboardType: TextInputType.emailAddress,
                      validator: (val) => AuthValidators.validateEmail(val, l10n),
                    ),
                    if (_emailMessage != null && _emailStatus != FieldAvailability.idle) ...[
                      const SizedBox(height: 4),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: Text(
                          _emailMessage!,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                            color: _emailStatus == FieldAvailability.available
                                ? colorScheme.primary
                                : colorScheme.error,
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),

                    // Username
                    AniTextField(
                      controller: _usernameController,
                      labelText: l10n.authUsername,
                      hintText: 'e.g. FrierenFan',
                      prefixIcon: Symbols.person,
                      suffix: _buildStatusSuffix(
                        _usernameStatus,
                        colorScheme,
                        idleRuleHint: AuthValidators.usernameRuleHint,
                      ),
                      validator: (val) => AuthValidators.validateUsername(val, l10n),
                    ),
                    if (_usernameMessage != null && _usernameStatus != FieldAvailability.idle) ...[
                      const SizedBox(height: 4),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: Text(
                          _usernameMessage!,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                            color: _usernameStatus == FieldAvailability.available
                                ? colorScheme.primary
                                : colorScheme.error,
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),

                    // Password
                    AniTextField(
                      controller: _passwordController,
                      labelText: l10n.authPassword,
                      hintText: l10n.authPasswordMinHint,
                      prefixIcon: Symbols.lock,
                      isPassword: true,
                      suffix: const FieldRuleTooltipIcon(
                        message: AuthValidators.passwordRuleHint,
                      ),
                      onSubmitted: (_) => isLoading ? null : _submit(),
                      validator: (val) => AuthValidators.validatePassword(val, l10n),
                    ),
                    const SizedBox(height: 8),
                    PasswordRequirementsChecklist(controller: _passwordController),
                    const SizedBox(height: 16),

                    Text(
                      l10n.authTermsNotice,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 11,
                        color: colorScheme.onSurfaceVariant.withValues(alpha: 0.8),
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Submit button
                    AniButton.primary(
                      label: l10n.authCreateAccount,
                      icon: Symbols.person_add,
                      isLoading: isLoading,
                      size: AniButtonSize.large,
                      isFullWidth: true,
                      onPressed: isLoading ? null : _submit,
                    ),

                    const SizedBox(height: 16),

                    // Login link
                    Wrap(
                      alignment: WrapAlignment.center,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 4,
                      runSpacing: 4,
                      children: [
                        Text(
                          l10n.authHaveAccount,
                          style: TextStyle(
                            fontSize: 12,
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                        AniButton.ghost(
                          size: AniButtonSize.small,
                          label: l10n.authSignIn,
                          onPressed: () {
                            ref.read(authStateProvider.notifier).clearError();
                            context.pushReplacement(AppRoutes.login);
                          },
                        ),
                      ],
                    ),
                  ],
                ),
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
}
