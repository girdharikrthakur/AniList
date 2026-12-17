import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/constants/app_constants.dart';
import 'package:anitrack/core/constants/app_spacing.dart';
import 'package:anitrack/core/l10n/app_locale.dart';
import 'package:anitrack/core/router/routes.dart';
import 'package:anitrack/core/theme/app_transitions.dart';
import 'package:anitrack/core/utils/external_url_launcher.dart';
import 'package:anitrack/features/auth/providers/auth_state_provider.dart';
import 'package:anitrack/features/auth/utils/auth_validators.dart';
import 'package:anitrack/features/auth/widgets/auth_feedback_widgets.dart';
import 'package:anitrack/features/settings/widgets/local_backend_section.dart';
import 'package:anitrack/shared/design_system/design_system.dart';
import 'package:anitrack/shared/widgets/glass_container.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _phoneController = TextEditingController();
  final _smsOtpController = TextEditingController();
  bool _needsEmailVerification = false;
  bool _useSmsLogin = false;
  bool _smsOtpSent = false;
  bool _sendingSmsOtp = false;
  int _smsCooldownSeconds = 0;
  String? _smsNotice;
  Timer? _smsCooldownTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        ref.read(authStateProvider.notifier).clearError();
      }
    });
  }

  @override
  void dispose() {
    _smsCooldownTimer?.cancel();
    _emailController.dispose();
    _passwordController.dispose();
    _phoneController.dispose();
    _smsOtpController.dispose();
    super.dispose();
  }

  void _startSmsCooldown(int seconds) {
    _smsCooldownTimer?.cancel();
    setState(() => _smsCooldownSeconds = seconds < 60 ? 60 : seconds);
    _smsCooldownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_smsCooldownSeconds <= 1) {
        timer.cancel();
        setState(() => _smsCooldownSeconds = 0);
      } else {
        setState(() => _smsCooldownSeconds -= 1);
      }
    });
  }

  Future<void> _sendSmsLoginOtp() async {
    if (_sendingSmsOtp || _smsCooldownSeconds > 0) return;
    final phone = _phoneController.text.trim();
    if (phone.length < 7) {
      InAppNotification.error(
        context,
        'Enter a valid phone number including country code (e.g., +15551234567).',
      );
      return;
    }

    setState(() {
      _sendingSmsOtp = true;
      _smsNotice = null;
    });
    final res = await ref.read(authStateProvider.notifier).sendPhoneLoginOtp(phone);
    if (!mounted) return;
    setState(() => _sendingSmsOtp = false);

    if (res.ok) {
      setState(() => _smsOtpSent = true);
      _startSmsCooldown(res.cooldownSeconds ?? 60);
      if (res.deliveryStatus == 'simulated') {
        setState(() => _smsNotice = res.message ?? 'SMS simulation mode: code logged on backend.');
        InAppNotification.warning(context, _smsNotice!);
      } else {
        InAppNotification.success(context, res.message ?? 'SMS verification code sent.');
      }
    } else {
      if ((res.cooldownSeconds ?? 0) > 0) {
        _startSmsCooldown(res.cooldownSeconds!);
      }
      InAppNotification.error(context, res.error ?? 'Failed to send SMS code.');
    }
  }

  Future<void> _verifySmsLoginOtp() async {
    if (ref.read(authStateProvider) is AuthLoading) return;
    final phone = _phoneController.text.trim();
    final code = _smsOtpController.text.trim();
    if (phone.length < 7) {
      InAppNotification.error(context, 'Enter a valid phone number.');
      return;
    }
    if (!RegExp(r'^\d{6}$').hasMatch(code)) {
      InAppNotification.error(context, 'Enter the 6-digit SMS code.');
      return;
    }

    final result = await ref.read(authStateProvider.notifier).verifyPhoneLoginOtp(
          phoneNumber: phone,
          code: code,
        );
    if (!mounted) return;
    if (result.ok) {
      _completeLoginNavigation(forceOnboardingCheck: true);
      return;
    }
    final challenge = result.challenge;
    if (challenge != null) {
      final verified = await showAniDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (_) => _TwoFactorChallengeDialog(challenge: challenge),
      );
      if (verified == true && mounted) {
        _completeLoginNavigation(forceOnboardingCheck: true);
      }
    }
  }

  void _completeLoginNavigation({bool forceOnboardingCheck = false}) {
    InAppNotification.success(context, context.l10n.authSignedInSuccess);
    final user = ref.read(currentUserProvider);
    if (user != null &&
        !user.profileCompleted &&
        (forceOnboardingCheck || user.isVerified)) {
      context.go(AppRoutes.onboarding);
      return;
    }
    final matches =
        GoRouter.of(context).routerDelegate.currentConfiguration.matches;
    final previousLocation = matches.length >= 2
        ? matches[matches.length - 2].matchedLocation
        : null;
    if (previousLocation != null &&
        !previousLocation.startsWith('/auth') &&
        context.canPop()) {
      context.pop();
    } else {
      context.go(AppRoutes.discover);
    }
  }

  Future<void> _startOAuthVerification(
    String providerKey,
    String providerLabel,
    AuthProviderCapability capability,
  ) async {
    if (providerKey == 'anilist') {
      await _startAniListOAuth(capability);
      return;
    }
    if (!capability.configured) {
      InAppNotification.warning(
        context,
        '$providerLabel OAuth is enabled but missing client credentials on server.',
      );
      return;
    }
    if (capability.healthState == 'failing') {
      InAppNotification.warning(
        context,
        '$providerLabel OAuth service health check is currently degraded.',
      );
    }

    final tokenCtrl = TextEditingController();
    String? modalError;

    final token = await showAniDialog<String>(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (dialogCtx, setModalState) => Dialog(
          backgroundColor: Colors.transparent,
          insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: GlassContainer(
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Icon(Symbols.verified_user, color: Theme.of(dialogCtx).colorScheme.primary),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Verify $providerLabel Sign-In',
                          style: Theme.of(dialogCtx).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    providerKey == 'google'
                        ? 'Paste your Google ID token to verify identity and sign in.'
                        : 'Paste your $providerLabel OAuth access token to verify identity and sign in.',
                    style: Theme.of(dialogCtx).textTheme.bodySmall,
                  ),
                  if (modalError != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      modalError!,
                      style: TextStyle(
                        color: Theme.of(dialogCtx).colorScheme.error,
                        fontSize: 12,
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  AniTextField(
                    controller: tokenCtrl,
                    labelText: '$providerLabel Token',
                    hintText: 'Paste token...',
                    prefixIcon: Symbols.key,
                  ),
                  const SizedBox(height: 14),
                  Wrap(
                    alignment: WrapAlignment.end,
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      AniButton.ghost(
                        label: 'Cancel',
                        onPressed: () => Navigator.of(dialogCtx).pop(),
                      ),
                      AniButton.primary(
                        label: 'Verify & Continue',
                        icon: Symbols.login,
                        onPressed: () {
                          final raw = tokenCtrl.text.trim();
                          if (raw.length < 8) {
                            setModalState(() => modalError = 'Enter a valid $providerLabel token.');
                            return;
                          }
                          Navigator.of(dialogCtx).pop(raw);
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
    );
    tokenCtrl.dispose();
    if (token == null || !mounted) return;

    final result = await ref.read(authStateProvider.notifier).loginWithOAuth(
          provider: providerKey,
          idTokenOrCode: token,
        );
    if (!mounted) return;
    if (result.ok) {
      _completeLoginNavigation(forceOnboardingCheck: true);
      return;
    }
    if (result.challenge != null) {
      final verified = await showAniDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (_) => _TwoFactorChallengeDialog(challenge: result.challenge!),
      );
      if (verified == true && mounted) {
        _completeLoginNavigation(forceOnboardingCheck: true);
      }
      return;
    }
    InAppNotification.error(
      context,
      result.error ?? '$providerLabel OAuth verification failed.',
    );
  }

  Future<void> _startAniListOAuth(AuthProviderCapability capability) async {
    if (!capability.configured) {
      InAppNotification.warning(
        context,
        'AniList OAuth is enabled but missing ANILIST_CLIENT_ID / SECRET on server.',
      );
      return;
    }

    final authUrlRes = await ref
        .read(authStateProvider.notifier)
        .fetchAniListAuthorizeUrl(purpose: 'login');
    if (!mounted) return;
    if (!authUrlRes.ok || authUrlRes.data == null) {
      InAppNotification.error(
        context,
        authUrlRes.error ?? 'Could not initialize AniList authorization.',
      );
      return;
    }

    final authData = authUrlRes.data!;
    await safeLaunchExternalUrl(
      authData.authorizeUrl,
      context: context,
      failureMessage: 'Could not open AniList authorization in browser.',
    );
    if (!mounted) return;

    final callbackCtrl = TextEditingController();
    String? modalError;
    final rawInput = await showAniDialog<String>(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (dialogCtx, setModalState) => Dialog(
          backgroundColor: Colors.transparent,
          insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: GlassContainer(
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Icon(
                        Symbols.sync_alt,
                        color: Theme.of(dialogCtx).colorScheme.primary,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Complete AniList Sign-In',
                          style: Theme.of(dialogCtx)
                              .textTheme
                              .titleMedium
                              ?.copyWith(fontWeight: FontWeight.w800),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Approve AniTrack on AniList in your browser. Mobile apps redirect back automatically; on desktop, paste the final redirect URL (or authorization code) below.',
                    style: Theme.of(dialogCtx).textTheme.bodySmall,
                  ),
                  if (modalError != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      modalError!,
                      style: TextStyle(
                        color: Theme.of(dialogCtx).colorScheme.error,
                        fontSize: 12,
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  AniTextField(
                    controller: callbackCtrl,
                    labelText: 'Redirect URL or Authorization Code',
                    hintText: 'anitrack://oauth/anilist/callback?code=...',
                    prefixIcon: Symbols.link,
                  ),
                  const SizedBox(height: 14),
                  Wrap(
                    alignment: WrapAlignment.end,
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      AniButton.ghost(
                        label: 'Re-open Browser',
                        onPressed: () => safeLaunchExternalUrl(
                          authData.authorizeUrl,
                          context: dialogCtx,
                        ),
                      ),
                      AniButton.ghost(
                        label: 'Cancel',
                        onPressed: () => Navigator.of(dialogCtx).pop(),
                      ),
                      AniButton.primary(
                        label: 'Complete Sign-In',
                        icon: Symbols.login,
                        onPressed: () {
                          final raw = callbackCtrl.text.trim();
                          if (raw.length < 4) {
                            setModalState(() => modalError =
                                'Paste the redirect URL or authorization code.');
                            return;
                          }
                          Navigator.of(dialogCtx).pop(raw);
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
    );
    callbackCtrl.dispose();
    if (rawInput == null || !mounted) return;

    final parsed = AuthStateNotifier.parseAniListCallbackInput(
      rawInput,
      fallbackState: authData.state,
    );
    if (parsed.code.isEmpty) {
      InAppNotification.error(context, 'Authorization code was missing.');
      return;
    }

    final result =
        await ref.read(authStateProvider.notifier).completeAniListOAuthCallback(
              code: parsed.code,
              state: parsed.state ?? authData.state,
              redirectUri: authData.redirectUri,
            );
    if (!mounted) return;
    if (result.ok) {
      ref.invalidate(anilistLinkStatusProvider);
      _completeLoginNavigation(forceOnboardingCheck: true);
      return;
    }
    if (result.challenge != null) {
      final verified = await showAniDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (_) => _TwoFactorChallengeDialog(challenge: result.challenge!),
      );
      if (verified == true && mounted) {
        ref.invalidate(anilistLinkStatusProvider);
        _completeLoginNavigation(forceOnboardingCheck: true);
      }
      return;
    }
    InAppNotification.error(
      context,
      result.error ?? 'AniList OAuth verification failed.',
    );
  }

  Future<void> _openUnverifiedEmailDialog() async {
    final outcome = await showAniDialog<LoginAttemptResult>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _UnverifiedEmailOtpDialog(
        email: _emailController.text.trim(),
        password: _passwordController.text,
      ),
    );
    if (!mounted || outcome == null) return;
    if (outcome.ok) {
      setState(() => _needsEmailVerification = false);
      _completeLoginNavigation(forceOnboardingCheck: true);
      return;
    }
    final challenge = outcome.challenge;
    if (challenge != null) {
      setState(() => _needsEmailVerification = false);
      final verified = await showAniDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (_) => _TwoFactorChallengeDialog(challenge: challenge),
      );
      if (verified == true && mounted) {
        _completeLoginNavigation(forceOnboardingCheck: true);
      }
    }
  }

  Future<void> _submit() async {
    if (ref.read(authStateProvider) is AuthLoading) return;
    if (!_formKey.currentState!.validate()) return;
    if (_needsEmailVerification) {
      setState(() => _needsEmailVerification = false);
    }

    final result = await ref
        .read(authStateProvider.notifier)
        .loginWithChallenge(_emailController.text, _passwordController.text);

    if (!mounted) return;
    if (result.ok) {
      _completeLoginNavigation();
      return;
    }

    if (result.requiresEmailVerification) {
      setState(() => _needsEmailVerification = true);
    }

    final challenge = result.challenge;
    if (challenge != null) {
      final verified = await showAniDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (_) => _TwoFactorChallengeDialog(challenge: challenge),
      );
      if (verified == true && mounted) {
        _completeLoginNavigation();
      }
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

    final capsAsync = ref.watch(authProvidersCapabilitiesProvider);
    final caps = capsAsync.valueOrNull;
    final enabledOAuthProviders = <({String key, String label, AuthProviderCapability cap})>[
      if (caps?.anilist.enabled == true)
        (key: 'anilist', label: 'AniList', cap: caps!.anilist),
      if (caps?.google.enabled == true)
        (key: 'google', label: 'Google', cap: caps!.google),
      if (caps?.github.enabled == true)
        (key: 'github', label: 'GitHub', cap: caps!.github),
      if (caps?.discord.enabled == true)
        (key: 'discord', label: 'Discord', cap: caps!.discord),
    ];

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.authSignIn),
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
                              l10n.authWelcomeBack(AppConstants.appName),
                              style: theme.textTheme.headlineSmall?.copyWith(
                                fontWeight: FontWeight.bold,
                                letterSpacing: -0.2,
                              ),
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 6),
                            Text(
                              l10n.authLoginSubtitle,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: colorScheme.onSurfaceVariant,
                                fontSize: 12,
                              ),
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 24),

                    if (errorMessage != null) ...[
                      AuthWarningBanner(
                        message: errorMessage,
                        tone: _needsEmailVerification
                            ? AuthBannerTone.warning
                            : AuthBannerTone.error,
                        tooltip: _needsEmailVerification
                            ? 'Email verification is required before signing in. Use Verify Email below.'
                            : null,
                      ),
                      if (_needsEmailVerification) ...[
                        const SizedBox(height: 10),
                        Tooltip(
                          message:
                              'Enter or resend your 6-digit verification code to verify this account.',
                          child: AniButton.tonal(
                            label: l10n.authVerifyEmailTitle,
                            icon: Symbols.mark_email_read,
                            size: AniButtonSize.small,
                            isFullWidth: true,
                            onPressed:
                                isLoading ? null : _openUnverifiedEmailDialog,
                          ),
                        ),
                      ],
                      const SizedBox(height: 16),
                    ],

                    if (caps?.smsOtp.isUsable == true) ...[
                      SegmentedButton<bool>(
                        segments: const [
                          ButtonSegment<bool>(
                            value: false,
                            icon: Icon(Symbols.mail, size: 16),
                            label: Text('Email'),
                          ),
                          ButtonSegment<bool>(
                            value: true,
                            icon: Icon(Symbols.sms, size: 16),
                            label: Text('Phone SMS'),
                          ),
                        ],
                        selected: {_useSmsLogin},
                        onSelectionChanged: (sel) {
                          ref.read(authStateProvider.notifier).clearError();
                          setState(() {
                            _useSmsLogin = sel.first;
                            _needsEmailVerification = false;
                          });
                        },
                      ),
                      const SizedBox(height: 16),
                    ],

                    if (_useSmsLogin) ...[
                      if (_smsNotice != null) ...[
                        AuthWarningBanner(
                          message: _smsNotice!,
                          tone: AuthBannerTone.warning,
                        ),
                        const SizedBox(height: 12),
                      ],
                      AniTextField(
                        controller: _phoneController,
                        labelText: 'Phone Number',
                        hintText: '+15551234567',
                        prefixIcon: Symbols.smartphone,
                        keyboardType: TextInputType.phone,
                      ),
                      const SizedBox(height: 12),
                      if (_smsOtpSent) ...[
                        AniTextField(
                          controller: _smsOtpController,
                          labelText: '6-Digit SMS Code',
                          hintText: '000000',
                          prefixIcon: Symbols.pin,
                          keyboardType: TextInputType.number,
                          onSubmitted: (_) => isLoading ? null : _verifySmsLoginOtp(),
                        ),
                        const SizedBox(height: 14),
                        AniButton.primary(
                          label: 'Verify & Sign In',
                          icon: Symbols.verified_user,
                          isLoading: isLoading,
                          size: AniButtonSize.large,
                          isFullWidth: true,
                          onPressed: isLoading ? null : _verifySmsLoginOtp,
                        ),
                        const SizedBox(height: 10),
                        AniButton.ghost(
                          size: AniButtonSize.small,
                          isFullWidth: true,
                          label: _smsCooldownSeconds > 0
                              ? 'Resend code in ${_smsCooldownSeconds}s'
                              : 'Resend SMS Code',
                          onPressed: (_sendingSmsOtp || _smsCooldownSeconds > 0)
                              ? null
                              : _sendSmsLoginOtp,
                        ),
                      ] else ...[
                        AniButton.primary(
                          label: _sendingSmsOtp ? 'Sending Code...' : 'Send SMS OTP',
                          icon: Symbols.sms,
                          isLoading: _sendingSmsOtp,
                          size: AniButtonSize.large,
                          isFullWidth: true,
                          onPressed: _sendingSmsOtp ? null : _sendSmsLoginOtp,
                        ),
                      ],
                    ] else ...[
                    // Email
                    AniTextField(
                      controller: _emailController,
                      labelText: l10n.authEmailAddress,
                      hintText: 'otaku@example.com',
                      prefixIcon: Symbols.mail,
                      keyboardType: TextInputType.emailAddress,
                      validator: (val) {
                        if (val == null || val.trim().isEmpty) return l10n.authEmailRequired;
                        if (!val.contains('@')) return l10n.authEmailInvalid;
                        return null;
                      },
                    ),
                    const SizedBox(height: 16),

                    // Password
                    AniTextField(
                      controller: _passwordController,
                      labelText: l10n.authPassword,
                      hintText: l10n.authPasswordHint,
                      prefixIcon: Symbols.lock,
                      isPassword: true,
                      onSubmitted: (_) => isLoading ? null : _submit(),
                      validator: (val) {
                        if (val == null || val.isEmpty) return l10n.authPasswordRequired;
                        return null;
                      },
                    ),
                    const SizedBox(height: 8),

                    // Forgot Password link
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                        onPressed: () {
                          final email = _emailController.text.trim();
                          final uri = email.isNotEmpty
                              ? Uri(path: AppRoutes.forgotPassword, queryParameters: {'email': email}).toString()
                              : AppRoutes.forgotPassword;
                          context.push(uri);
                        },
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        child: Text(
                          l10n.authForgotPassword,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: colorScheme.primary,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),

                    // Submit button
                    AniButton.primary(
                      label: l10n.authSignIn,
                      icon: Symbols.login,
                      isLoading: isLoading,
                      size: AniButtonSize.large,
                      isFullWidth: true,
                      onPressed: isLoading ? null : _submit,
                    ),
                    ],

                    if (enabledOAuthProviders.isNotEmpty) ...[
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Expanded(child: Divider(color: colorScheme.outlineVariant.withValues(alpha: 0.4))),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            child: Text(
                              'OR CONTINUE WITH',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: colorScheme.onSurfaceVariant,
                                fontSize: 10,
                                letterSpacing: 0.8,
                              ),
                            ),
                          ),
                          Expanded(child: Divider(color: colorScheme.outlineVariant.withValues(alpha: 0.4))),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        alignment: WrapAlignment.center,
                        children: enabledOAuthProviders.map((entry) {
                          final degraded = entry.cap.healthState == 'failing' || !entry.cap.configured;
                          return AniButton.outline(
                            size: AniButtonSize.small,
                            icon: entry.key == 'anilist'
                                ? Symbols.sync_alt
                                : entry.key == 'google'
                                    ? Symbols.passkey
                                    : entry.key == 'github'
                                        ? Symbols.code
                                        : Symbols.forum,
                            label: degraded ? '${entry.label} (!)' : entry.label,
                            onPressed: isLoading
                                ? null
                                : () => _startOAuthVerification(entry.key, entry.label, entry.cap),
                          );
                        }).toList(),
                      ),
                    ],

                    const SizedBox(height: 16),

                    // Register link
                    Wrap(
                      alignment: WrapAlignment.center,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 4,
                      runSpacing: 4,
                      children: [
                        Text(
                          l10n.authNoAccount,
                          style: TextStyle(
                            fontSize: 12,
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                        AniButton.ghost(
                          size: AniButtonSize.small,
                          label: l10n.authCreateAccount,
                          onPressed: () {
                            ref.read(authStateProvider.notifier).clearError();
                            context.pushReplacement(AppRoutes.register);
                          },
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Center(
                      child: AniButton.ghost(
                        size: AniButtonSize.small,
                        icon: Symbols.dns,
                        label: 'Configure Local Backend Port',
                        onPressed: () => LocalBackendDialog.show(context),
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
  },
),
);
  }
}

class _TwoFactorChallengeDialog extends ConsumerStatefulWidget {
  final TwoFactorChallenge challenge;

  const _TwoFactorChallengeDialog({required this.challenge});

  @override
  ConsumerState<_TwoFactorChallengeDialog> createState() =>
      _TwoFactorChallengeDialogState();
}

class _TwoFactorChallengeDialogState
    extends ConsumerState<_TwoFactorChallengeDialog> {
  final _codeController = TextEditingController();
  late String _selectedFactor;
  bool _rememberDevice = false;
  bool _isSendingOtp = false;
  bool _isVerifying = false;
  String? _statusMessage;
  String? _deliveryStatus;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    final methods = widget.challenge.allowedMethods;
    _selectedFactor = methods.contains(widget.challenge.primaryMethod)
        ? widget.challenge.primaryMethod
        : (methods.isNotEmpty ? methods.first : 'totp');
  }

  @override
  void dispose() {
    _codeController.dispose();
    super.dispose();
  }

  String _factorLabel(String factor) {
    return switch (factor) {
      'totp' => 'Authenticator',
      'email' => 'Email Code',
      'sms' => 'SMS Code',
      'recovery_code' => 'Recovery Code',
      _ => factor.toUpperCase(),
    };
  }

  bool get _isOtpDeliveryFactor =>
      _selectedFactor == 'email' || _selectedFactor == 'sms';

  Future<void> _sendOtp() async {
    if (_isSendingOtp || !_isOtpDeliveryFactor) return;
    setState(() {
      _isSendingOtp = true;
      _errorMessage = null;
      _statusMessage = null;
      _deliveryStatus = null;
    });
    final res = await ref.read(authStateProvider.notifier).sendTwoFactorOtp(
          mfaToken: widget.challenge.mfaToken,
          factor: _selectedFactor,
        );
    if (!mounted) return;
    final channelName = _selectedFactor == 'sms' ? 'SMS' : 'Email';
    setState(() {
      _isSendingOtp = false;
      _deliveryStatus = res.deliveryStatus;
      if (res.ok) {
        _statusMessage = res.message ?? '$channelName verification code sent.';
      } else {
        _errorMessage = res.error ?? 'Failed to send $channelName verification code.';
      }
    });
    if (res.ok) {
      if (res.deliveryStatus == 'simulated') {
        InAppNotification.warning(
          context,
          res.message ?? '$channelName gateway is running in dev simulation mode.',
        );
      } else {
        InAppNotification.success(
          context,
          res.message ?? '$channelName verification code sent.',
        );
      }
    } else {
      InAppNotification.error(
        context,
        '$channelName send failed: ${res.error ?? 'Service unavailable. Try another method.'}',
      );
    }
  }

  Future<void> _verify() async {
    final code = _codeController.text.trim();
    if (code.length < 4) {
      setState(() => _errorMessage = 'Enter the verification code (min 4 characters).');
      return;
    }
    if (_isVerifying) return;
    setState(() {
      _isVerifying = true;
      _errorMessage = null;
    });
    final res = await ref.read(authStateProvider.notifier).verifyTwoFactorLogin(
          mfaToken: widget.challenge.mfaToken,
          factor: _selectedFactor,
          code: code,
          rememberDevice: _rememberDevice,
        );
    if (!mounted) return;
    if (res.ok) {
      Navigator.of(context).pop(true);
      return;
    }
    setState(() {
      _isVerifying = false;
      _errorMessage = res.error ?? 'Verification failed. Please try again.';
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final methods = widget.challenge.allowedMethods.contains('recovery_code')
        ? widget.challenge.allowedMethods
        : [...widget.challenge.allowedMethods, 'recovery_code'];

    String subtitle = 'Enter the security code from your verification method.';
    if (_selectedFactor == 'email' && widget.challenge.maskedEmail != null) {
      subtitle = 'Send or enter the 6-digit code sent to ${widget.challenge.maskedEmail}.';
    } else if (_selectedFactor == 'sms' && widget.challenge.maskedPhone != null) {
      subtitle = 'Send or enter the 6-digit code sent to ${widget.challenge.maskedPhone}.';
    } else if (_selectedFactor == 'recovery_code') {
      subtitle = 'Enter one of your single-use account recovery codes.';
    }

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: GlassContainer(
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: colorScheme.primary.withValues(alpha: 0.14),
                      borderRadius: AniSurfaceStyle.mediaBorderRadiusOf(
                        context,
                        compact: true,
                      ),
                    ),
                    child: Icon(
                      Symbols.verified_user,
                      size: 22,
                      color: colorScheme.primary,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Two-Factor Verification',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          subtitle,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: methods.map((method) {
                  final selected = method == _selectedFactor;
                  return ChoiceChip(
                    label: Text(_factorLabel(method)),
                    selected: selected,
                    onSelected: _isVerifying
                        ? null
                        : (_) {
                            setState(() {
                              _selectedFactor = method;
                              _errorMessage = null;
                              _statusMessage = null;
                            });
                          },
                  );
                }).toList(),
              ),
              if (_isOtpDeliveryFactor) ...[
                const SizedBox(height: 12),
                Align(
                  alignment: Alignment.centerLeft,
                  child: AniButton.tonal(
                    size: AniButtonSize.small,
                    icon: Symbols.send,
                    label: _isSendingOtp ? 'Sending...' : 'Send Code',
                    isLoading: _isSendingOtp,
                    onPressed: _isSendingOtp || _isVerifying ? null : _sendOtp,
                  ),
                ),
              ],
              if (_statusMessage != null) ...[
                const SizedBox(height: 10),
                Text(
                  _statusMessage!,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: _deliveryStatus == 'simulated'
                        ? Colors.amber
                        : colorScheme.primary,
                  ),
                ),
              ],
              if (_errorMessage != null) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: colorScheme.errorContainer.withValues(alpha: 0.3),
                    borderRadius: AniSurfaceStyle.panelBorderRadiusOf(context),
                    border: Border.all(
                      color: colorScheme.error.withValues(alpha: 0.4),
                    ),
                  ),
                  child: Text(
                    _errorMessage!,
                    style: TextStyle(color: colorScheme.error, fontSize: 12),
                  ),
                ),
              ],
              const SizedBox(height: 14),
              AniTextField(
                controller: _codeController,
                labelText: _selectedFactor == 'recovery_code'
                    ? 'Recovery Code'
                    : 'Verification Code',
                hintText: _selectedFactor == 'recovery_code'
                    ? 'XXXX-XXXX'
                    : '000000',
                prefixIcon: Symbols.pin,
                keyboardType: _selectedFactor == 'recovery_code'
                    ? TextInputType.text
                    : TextInputType.number,
                onSubmitted: (_) => _verify(),
              ),
              const SizedBox(height: 8),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                dense: true,
                value: _rememberDevice,
                onChanged: _isVerifying
                    ? null
                    : (val) => setState(() => _rememberDevice = val ?? false),
                title: Text(
                  'Remember this device',
                  style: theme.textTheme.bodySmall,
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                alignment: WrapAlignment.end,
                spacing: 8,
                runSpacing: 8,
                children: [
                  AniButton.ghost(
                    label: 'Cancel',
                    onPressed: _isVerifying
                        ? null
                        : () => Navigator.of(context).pop(false),
                  ),
                  AniButton.primary(
                    icon: Symbols.check_circle,
                    label: 'Verify & Sign In',
                    isLoading: _isVerifying,
                    onPressed: _isVerifying ? null : _verify,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _UnverifiedEmailOtpDialog extends ConsumerStatefulWidget {
  final String email;
  final String password;

  const _UnverifiedEmailOtpDialog({
    required this.email,
    required this.password,
  });

  @override
  ConsumerState<_UnverifiedEmailOtpDialog> createState() =>
      _UnverifiedEmailOtpDialogState();
}

class _UnverifiedEmailOtpDialogState
    extends ConsumerState<_UnverifiedEmailOtpDialog> {
  final _formKey = GlobalKey<FormState>();
  final _codeController = TextEditingController();
  bool _isSending = false;
  bool _isVerifying = false;
  int _cooldownSeconds = 0;
  Timer? _cooldownTimer;
  String? _statusMessage;
  String? _errorMessage;

  @override
  void dispose() {
    _cooldownTimer?.cancel();
    _codeController.dispose();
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

  Future<void> _sendOtp() async {
    if (_isSending || _cooldownSeconds > 0) return;
    setState(() {
      _isSending = true;
      _errorMessage = null;
      _statusMessage = null;
    });
    final res = await ref.read(authStateProvider.notifier).resendUnverifiedEmailOtp(
          email: widget.email,
          password: widget.password,
        );
    if (!mounted) return;
    setState(() => _isSending = false);
    if (res.ok) {
      final wait = (res.cooldownSeconds ?? 60) < 60 ? 60 : (res.cooldownSeconds ?? 60);
      _startCooldown(wait);
      setState(() {
        _statusMessage = res.deliveryStatus == 'simulated'
            ? (res.message ?? 'Email simulated in dev console.')
            : (res.message ?? 'Verification code sent to ${widget.email}.');
      });
    } else {
      if (res.cooldownSeconds != null && res.cooldownSeconds! > 0) {
        _startCooldown(res.cooldownSeconds!);
      }
      setState(() => _errorMessage = res.error ?? 'Failed to send verification code.');
    }
  }

  Future<void> _verify() async {
    if (_isVerifying) return;
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _isVerifying = true;
      _errorMessage = null;
    });
    final res = await ref.read(authStateProvider.notifier).verifyUnverifiedEmailOtp(
          email: widget.email,
          password: widget.password,
          code: _codeController.text.trim(),
        );
    if (!mounted) return;
    setState(() => _isVerifying = false);
    if (res.ok || res.challenge != null) {
      Navigator.of(context).pop(res);
    } else {
      setState(() => _errorMessage = res.error ?? 'Verification failed.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: GlassContainer(
          padding: const EdgeInsets.all(20),
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(Symbols.mark_email_read, color: colorScheme.primary, size: 22),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        l10n.authVerifyEmailTitle,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  l10n.authEnterSixDigitEmail(widget.email),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 12),
                if (_errorMessage != null) ...[
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: colorScheme.errorContainer.withValues(alpha: 0.35),
                      borderRadius: AniSurfaceStyle.panelBorderRadiusOf(context),
                      border: Border.all(
                        color: colorScheme.error.withValues(alpha: 0.4),
                      ),
                    ),
                    child: Text(
                      _errorMessage!,
                      style: TextStyle(color: colorScheme.error, fontSize: 12),
                    ),
                  ),
                  const SizedBox(height: 10),
                ],
                if (_statusMessage != null) ...[
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: colorScheme.primaryContainer.withValues(alpha: 0.25),
                      borderRadius: AniSurfaceStyle.panelBorderRadiusOf(context),
                    ),
                    child: Text(
                      _statusMessage!,
                      style: TextStyle(color: colorScheme.primary, fontSize: 12),
                    ),
                  ),
                  const SizedBox(height: 10),
                ],
                AniTextField(
                  controller: _codeController,
                  labelText: l10n.authSixDigitVerificationCode,
                  hintText: '123456',
                  prefixIcon: Symbols.pin,
                  keyboardType: TextInputType.number,
                  autofocus: true,
                  onSubmitted: (_) => _isVerifying ? null : _verify(),
                  validator: (val) => AuthValidators.validateOtpCode(
                    val,
                    l10n.authSixDigitVerificationCode,
                  ),
                ),
                const SizedBox(height: 10),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Tooltip(
                    message: _cooldownSeconds > 0
                        ? 'Please wait $_cooldownSeconds seconds before requesting another verification code.'
                        : 'Send a fresh 6-digit code to ${widget.email}',
                    child: AniButton.ghost(
                      size: AniButtonSize.small,
                      icon: Symbols.refresh,
                      label: _cooldownSeconds > 0
                          ? l10n.authResendInSeconds(_cooldownSeconds)
                          : l10n.authResendCode,
                      isLoading: _isSending,
                      onPressed:
                          (_isSending || _cooldownSeconds > 0) ? null : _sendOtp,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  alignment: WrapAlignment.end,
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    AniButton.ghost(
                      label: 'Cancel',
                      onPressed: _isVerifying
                          ? null
                          : () => Navigator.of(context).pop(null),
                    ),
                    AniButton.primary(
                      icon: Symbols.verified,
                      label: 'Verify & Sign In',
                      isLoading: _isVerifying,
                      onPressed: _isVerifying ? null : _verify,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
