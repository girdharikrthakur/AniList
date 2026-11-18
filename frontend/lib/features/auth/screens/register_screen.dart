import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/constants/app_constants.dart';
import 'package:anitrack/core/constants/app_spacing.dart';
import 'package:anitrack/core/router/routes.dart';
import 'package:anitrack/features/auth/providers/auth_state_provider.dart';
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
        _usernameMessage = 'Username must be at least 3 characters';
      });
      return;
    }

    if (text.length > 50 || text.contains(' ')) {
      setState(() {
        _usernameStatus = FieldAvailability.invalid;
        _usernameMessage = '3-50 characters with no spaces';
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

  Widget? _buildStatusSuffix(FieldAvailability status, ColorScheme colorScheme) {
    switch (status) {
      case FieldAvailability.checking:
        return Padding(
          padding: const EdgeInsets.only(right: 8),
          child: SizedBox(
            width: 14,
            height: 14,
            child: CircularProgressIndicator(
              strokeWidth: 1.8,
              color: colorScheme.primary,
            ),
          ),
        );
      case FieldAvailability.available:
        return Padding(
          padding: const EdgeInsets.only(right: 8),
          child: Icon(Symbols.check_circle, size: 16, color: colorScheme.primary),
        );
      case FieldAvailability.unavailable:
      case FieldAvailability.invalid:
        return Padding(
          padding: const EdgeInsets.only(right: 8),
          child: Icon(Symbols.cancel, size: 16, color: colorScheme.error),
        );
      case FieldAvailability.idle:
        return null;
    }
  }

  Future<void> _submit() async {
    if (_usernameStatus == FieldAvailability.unavailable) {
      AniToast.error(context, 'This username is already taken. Please choose another.');
      return;
    }
    if (_emailStatus == FieldAvailability.unavailable) {
      AniToast.error(context, 'This email is already registered. Please sign in instead.');
      return;
    }
    if (!_formKey.currentState!.validate()) return;

    final success = await ref.read(authStateProvider.notifier).register(
      _emailController.text,
      _usernameController.text,
      _passwordController.text,
    );

    if (success && mounted) {
      AniToast.success(context, 'Account created! Enter the verification code sent to your email.');
      context.pushReplacement(AppRoutes.verifyEmail);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final authState = ref.watch(authStateProvider);
    final isLoading = authState is AuthLoading;
    final errorMessage = authState is Unauthenticated ? authState.error : null;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Create Account'),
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
                        child: Form(
                          key: _formKey,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                            // App Brand Mark & Heading
                            const Center(
                              child: AniBrandMark(
                                iconSize: 36,
                                padding: 13,
                              ),
                            ),
                            const SizedBox(height: 18),
                            Text(
                              'Join ${AppConstants.appName}',
                              style: theme.textTheme.headlineSmall?.copyWith(
                                fontWeight: FontWeight.bold,
                                letterSpacing: -0.2,
                              ),
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'Track, discover, and organize your anime journey.',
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
                      labelText: 'Email Address',
                      hintText: 'otaku@example.com',
                      prefixIcon: Symbols.mail,
                      suffix: _buildStatusSuffix(_emailStatus, colorScheme),
                      keyboardType: TextInputType.emailAddress,
                      validator: (val) {
                        if (val == null || val.trim().isEmpty) return 'Please enter your email';
                        if (!val.contains('@')) return 'Enter a valid email address';
                        return null;
                      },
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
                      labelText: 'Username',
                      hintText: 'e.g. FrierenFan',
                      prefixIcon: Symbols.person,
                      suffix: _buildStatusSuffix(_usernameStatus, colorScheme),
                      validator: (val) {
                        if (val == null || val.trim().length < 3) return 'Username must be at least 3 characters';
                        return null;
                      },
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
                      labelText: 'Password',
                      hintText: 'Min 8 characters',
                      prefixIcon: Symbols.lock,
                      isPassword: true,
                      onSubmitted: (_) => _submit(),
                      validator: (val) {
                        if (val == null || val.length < 8) return 'Password must be at least 8 characters';
                        return null;
                      },
                    ),
                    const SizedBox(height: 16),

                    Text(
                      'By creating an account, you agree to AniTrack\'s Terms of Service and Privacy Policy.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 11,
                        color: colorScheme.onSurfaceVariant.withValues(alpha: 0.8),
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Submit button
                    AniButton.primary(
                      label: 'Create Account',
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
                          'Already have an account?',
                          style: TextStyle(
                            fontSize: 12,
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                        AniButton.ghost(
                          size: AniButtonSize.small,
                          label: 'Sign In',
                          onPressed: () =>
                              context.pushReplacement(AppRoutes.login),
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
    ),
  );
},
),
),
);
  }
}
