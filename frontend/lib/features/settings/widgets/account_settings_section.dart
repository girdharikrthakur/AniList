import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/l10n/app_locale.dart';
import 'package:anitrack/core/constants/regions.dart';
import 'package:anitrack/core/providers/feature_flags_provider.dart';
import 'package:anitrack/core/router/routes.dart';
import 'package:anitrack/core/theme/app_colors.dart';
import 'package:anitrack/core/theme/app_transitions.dart';
import 'package:anitrack/core/utils/external_url_launcher.dart';
import 'package:anitrack/features/auth/providers/auth_state_provider.dart';
import 'package:anitrack/features/auth/utils/auth_validators.dart';
import 'package:anitrack/features/auth/widgets/auth_feedback_widgets.dart';
import 'package:anitrack/features/auth/widgets/profile_setup_fields.dart';
import 'package:anitrack/features/profile/widgets/account_profile_overview.dart';
import 'package:anitrack/features/settings/utils/setting_availability.dart';
import 'package:anitrack/shared/design_system/design_system.dart';
import 'package:anitrack/shared/widgets/glass_container.dart';

class AccountSettingsSection extends ConsumerWidget {
  const AccountSettingsSection({super.key});

  Widget _buildCard(BuildContext context, {required List<Widget> children}) {
    return Container(
      decoration: AppSurfaces.cardDecoration(context),
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          children: children,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final currentUser = ref.watch(currentUserProvider);
    final isAuthenticated = currentUser != null;

    if (!isAuthenticated) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const OtakuProfileRankCard(currentUser: null),
          const SizedBox(height: 16),
          _buildCard(
            context,
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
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
                          child: Icon(Symbols.person_off, color: colorScheme.primary, size: 22),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                l10n.accountGuestMode,
                                style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                l10n.accountGuestSubtitle,
                                style: theme.textTheme.bodySmall?.copyWith(color: colorScheme.onSurfaceVariant),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: AniButton.primary(
                            icon: Symbols.login,
                            label: l10n.authSignIn,
                            onPressed: () => context.push(AppRoutes.login),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: AniButton.outline(
                            icon: Symbols.person_add,
                            label: l10n.authCreateAccount,
                            onPressed: () => context.push(AppRoutes.register),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const Divider(height: 1, thickness: 0.5),
              ListTile(
                leading: const Icon(Symbols.lock_reset),
                title: Text(l10n.accountResetPassword),
                subtitle: Text(l10n.accountResetPasswordSub),
                trailing: const Icon(Symbols.chevron_right),
                onTap: () => context.push(AppRoutes.forgotPassword),
              ),
            ],
          ),
          const SizedBox(height: 24),
          const AccountAnalyticsAndTasteSection(),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OtakuProfileRankCard(currentUser: currentUser),
        const SizedBox(height: 16),
        _buildCard(
          context,
          children: [
            ListTile(
              leading: Tooltip(
                message: currentUser.isVerified
                    ? 'Email address verified'
                    : 'Warning: your email is unverified. Verify it for account recovery and security alerts.',
                child: Icon(
                  currentUser.isVerified ? Symbols.verified : Symbols.mark_email_unread,
                  color: AppColors.adaptAccent(
                    context,
                    currentUser.isVerified ? Colors.green : Colors.amber,
                  ),
                ),
              ),
              title: Text(currentUser.isVerified ? l10n.accountEmailVerified : l10n.accountEmailUnverified),
              subtitle: Text(
                currentUser.isVerified
                    ? l10n.accountEmailVerifiedSub
                    : l10n.accountEmailUnverifiedSub,
              ),
              trailing: !currentUser.isVerified
                  ? Tooltip(
                      message: 'Send a 6-digit verification OTP to ${currentUser.email}',
                      child: AniButton.tonal(
                        size: AniButtonSize.small,
                        label: l10n.accountVerifyNow,
                        onPressed: () => context.push('${AppRoutes.verifyEmail}?send=1'),
                      ),
                    )
                  : null,
            ),
            const Divider(height: 1, thickness: 0.5),
            ListTile(
              leading: Icon(
                currentUser.phoneVerified ? Symbols.sms : Symbols.smartphone,
                color: AppColors.adaptAccent(
                  context,
                  currentUser.phoneVerified ? Colors.green : colorScheme.primary,
                ),
              ),
              title: Text(
                currentUser.phoneVerified
                    ? 'Phone Verified (SMS 2FA Ready)'
                    : 'Phone Number & SMS Verification',
              ),
              subtitle: Text(
                currentUser.phoneVerified
                    ? 'Your verified phone number can receive SMS security codes.'
                    : 'Link and verify a phone number to receive SMS OTP codes.',
              ),
              trailing: AniButton.tonal(
                size: AniButtonSize.small,
                label: currentUser.phoneVerified ? 'Update' : 'Verify',
                onPressed: () => showAniDialog(
                  context: context,
                  builder: (_) => const _PhoneVerificationDialog(),
                ),
              ),
            ),
            const Divider(height: 1, thickness: 0.5),
            ListTile(
              leading: Icon(Symbols.badge, color: colorScheme.primary),
              title: const Text('Edit Profile'),
              subtitle: Text(
                'Username: ${currentUser.username} · Region: ${AniRegions.labelFor(currentUser.countryCode)}',
              ),
              trailing: AniButton.tonal(
                size: AniButtonSize.small,
                label: 'Edit',
                onPressed: () => showAniDialog(
                  context: context,
                  builder: (_) => _EditProfileDialog(
                    initialUsername: currentUser.username,
                    initialAvatarUrl: currentUser.avatarUrl ?? '',
                    initialCountryCode: currentUser.countryCode,
                  ),
                ),
              ),
            ),
            Consumer(
              builder: (context, innerRef, _) {
                final flags = innerRef.watch(featureFlagsProvider);
                if (!SettingAvailability.isAniListSyncAvailable(flags)) {
                  return const SizedBox.shrink();
                }
                final alAsync = innerRef.watch(anilistLinkStatusProvider);
                final alStatus = alAsync.valueOrNull;
                final isLinked = alStatus?.linked == true;
                final isExpired = alStatus?.isExpired == true;
                final subtitleText = isLinked
                    ? (isExpired
                        ? 'AniList token expired — reconnect to resume two-way watchlist sync.'
                        : 'Connected as ${alStatus?.anilistUsername ?? "AniList #${alStatus?.anilistUserId ?? ""}"}')
                    : 'Connect your AniList account for two-way watchlist sync.';
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Divider(height: 1, thickness: 0.5),
                    ListTile(
                      leading: Icon(
                        Symbols.sync_alt,
                        color: isLinked && !isExpired
                            ? AppColors.adaptAccent(context, Colors.green)
                            : colorScheme.primary,
                      ),
                      title: const Text('AniList Account Sync'),
                      subtitle: Text(subtitleText),
                      trailing: isLinked && !isExpired
                          ? AniButton.ghost(
                              size: AniButtonSize.small,
                              label: 'Disconnect',
                              onPressed: () async {
                                final res = await innerRef
                                    .read(authStateProvider.notifier)
                                    .unlinkAniListAccount();
                                if (!context.mounted) return;
                                if (res.ok) {
                                  innerRef.invalidate(anilistLinkStatusProvider);
                                  InAppNotification.info(
                                    context,
                                    'AniList account disconnected.',
                                  );
                                } else {
                                  InAppNotification.error(
                                    context,
                                    res.error ?? 'Failed to disconnect AniList.',
                                  );
                                }
                              },
                            )
                          : AniButton.tonal(
                              size: AniButtonSize.small,
                              label: isExpired ? 'Reconnect' : 'Connect',
                              onPressed: () async {
                                final urlRes = await innerRef
                                    .read(authStateProvider.notifier)
                                    .fetchAniListAuthorizeUrl(purpose: 'link');
                                if (!context.mounted) return;
                                if (!urlRes.ok || urlRes.data == null) {
                                  InAppNotification.error(
                                    context,
                                    urlRes.error ??
                                        'AniList OAuth is not configured on server.',
                                  );
                                  return;
                                }
                                final authData = urlRes.data!;
                                await safeLaunchExternalUrl(
                              authData.authorizeUrl,
                              context: context,
                            );
                            if (!context.mounted) return;
                            final codeCtrl = TextEditingController();
                            final raw = await showAniDialog<String>(
                              context: context,
                              builder: (dCtx) => Dialog(
                                backgroundColor: Colors.transparent,
                                child: ConstrainedBox(
                                  constraints: const BoxConstraints(maxWidth: 420),
                                  child: GlassContainer(
                                    padding: const EdgeInsets.all(20),
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        Text(
                                          'Link AniList Account',
                                          style: Theme.of(dCtx)
                                              .textTheme
                                              .titleMedium
                                              ?.copyWith(
                                                  fontWeight: FontWeight.w800),
                                        ),
                                        const SizedBox(height: 8),
                                        Text(
                                          'Authorize AniTrack in the browser, then paste the redirect URL or code if your OS does not redirect automatically.',
                                          style: Theme.of(dCtx).textTheme.bodySmall,
                                        ),
                                        const SizedBox(height: 12),
                                        AniTextField(
                                          controller: codeCtrl,
                                          labelText: 'Redirect URL or Code',
                                          prefixIcon: Symbols.link,
                                        ),
                                        const SizedBox(height: 14),
                                        Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.end,
                                          children: [
                                            AniButton.ghost(
                                              label: 'Cancel',
                                              onPressed: () =>
                                                  Navigator.of(dCtx).pop(),
                                            ),
                                            const SizedBox(width: 8),
                                            AniButton.primary(
                                              label: 'Link',
                                              onPressed: () =>
                                                  Navigator.of(dCtx).pop(
                                                      codeCtrl.text.trim()),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            );
                            codeCtrl.dispose();
                            if (raw == null || raw.isEmpty || !context.mounted) {
                              return;
                            }
                            final parsed =
                                AuthStateNotifier.parseAniListCallbackInput(
                              raw,
                              fallbackState: authData.state,
                            );
                            final linkRes = await innerRef
                                .read(authStateProvider.notifier)
                                .linkAniListAccount(
                                  code: parsed.code,
                                  state: parsed.state ?? authData.state,
                                  redirectUri: authData.redirectUri,
                                );
                            if (!context.mounted) return;
                            if (linkRes.ok) {
                              innerRef.invalidate(anilistLinkStatusProvider);
                              InAppNotification.success(
                                context,
                                'AniList account connected.',
                              );
                            } else {
                                InAppNotification.error(
                                  context,
                                  linkRes.error ??
                                      'Could not connect AniList account.',
                                );
                              }
                            },
                          ),
                    ),
                  ],
                );
              },
            ),
            const Divider(height: 1, thickness: 0.5),
            ListTile(
              leading: Icon(Symbols.verified_user, color: colorScheme.primary),
              title: const Text('Two-Factor Authentication (2FA)'),
              subtitle: const Text(
                'Configure authenticator app (TOTP), manage backup codes, or toggle 2FA protection.',
              ),
              trailing: AniButton.tonal(
                size: AniButtonSize.small,
                label: 'Manage',
                onPressed: () => showAniDialog(
                  context: context,
                  builder: (_) => const _TwoFactorManagementDialog(),
                ),
              ),
            ),
            const Divider(height: 1, thickness: 0.5),
            ListTile(
              leading: Icon(Symbols.security, color: colorScheme.primary),
              title: const Text('Active Sessions & Security Log'),
              subtitle: const Text(
                'Inspect every logged-in device, sign out unrecognized sessions, and review recent login activity.',
              ),
              trailing: AniButton.tonal(
                size: AniButtonSize.small,
                label: 'Manage',
                onPressed: () => showAniDialog(
                  context: context,
                  builder: (_) => const _ActiveSessionsDialog(),
                ),
              ),
            ),
            const Divider(height: 1, thickness: 0.5),
            ListTile(
              leading: Icon(Symbols.devices, color: colorScheme.primary),
              title: const Text('Trusted Devices'),
              subtitle: const Text(
                'Review remembered devices that skip 2FA prompts and revoke unrecognized sessions.',
              ),
              trailing: AniButton.tonal(
                size: AniButtonSize.small,
                label: 'Review',
                onPressed: () => showAniDialog(
                  context: context,
                  builder: (_) => const _TrustedDevicesDialog(),
                ),
              ),
            ),
            const Divider(height: 1, thickness: 0.5),
            ListTile(
              leading: const Icon(Symbols.lock_reset),
              title: Text(l10n.accountChangeResetPassword),
              subtitle: Text(l10n.accountChangeResetPasswordSub),
              trailing: const Icon(Symbols.chevron_right),
              onTap: () => showAniDialog(
                context: context,
                builder: (_) => _ChangePasswordDialog(email: currentUser.email),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        _buildCard(
          context,
          children: [
            ListTile(
              leading: Icon(Symbols.logout, color: colorScheme.error),
              title: Text(
                l10n.accountSignOut,
                style: TextStyle(color: colorScheme.error, fontWeight: FontWeight.w600),
              ),
              subtitle: Text(l10n.accountSignOutSub),
              onTap: () async {
                await ref.read(authStateProvider.notifier).logout();
                if (context.mounted) {
                  InAppNotification.info(context, l10n.accountSignedOutToast);
                  if (context.canPop()) {
                    context.pop();
                  } else {
                    context.go(AppRoutes.profile);
                  }
                }
              },
            ),
          ],
        ),
        const SizedBox(height: 24),
        const AccountAnalyticsAndTasteSection(),
      ],
    );
  }
}

class _ChangePasswordDialog extends ConsumerStatefulWidget {
  final String email;

  const _ChangePasswordDialog({required this.email});

  @override
  ConsumerState<_ChangePasswordDialog> createState() =>
      _ChangePasswordDialogState();
}

class _ChangePasswordDialogState extends ConsumerState<_ChangePasswordDialog> {
  final _formKey = GlobalKey<FormState>();
  final _currentCtrl = TextEditingController();
  final _newCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();
  bool _isSubmitting = false;
  String? _error;

  @override
  void dispose() {
    _currentCtrl.dispose();
    _newCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate() || _isSubmitting) return;
    setState(() {
      _isSubmitting = true;
      _error = null;
    });
    final res = await ref.read(authStateProvider.notifier).changePassword(
          currentPassword: _currentCtrl.text,
          newPassword: _newCtrl.text,
        );
    if (!mounted) return;
    setState(() => _isSubmitting = false);
    if (res.ok) {
      Navigator.of(context).pop();
      InAppNotification.success(
        context,
        'Password updated. Please sign in with your new password.',
      );
      context.go(AppRoutes.login);
    } else {
      setState(() => _error = res.error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return AniDialog(
      icon: Symbols.lock_reset,
      title: l10n.accountChangeResetPassword,
      maxWidth: 420,
      actions: [
        AniButton.ghost(
          label: l10n.cancel,
          onPressed: _isSubmitting ? null : () => AniDialog.pop<void>(context),
        ),
        AniButton.primary(
          label: 'Update Password',
          isLoading: _isSubmitting,
          onPressed: _isSubmitting ? null : _submit,
        ),
      ],
      child: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Update password for ${widget.email}, or request a 6-digit email reset OTP if you do not remember your current password.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: cs.onSurfaceVariant,
                  height: 1.35,
                ),
              ),
              const SizedBox(height: 10),
              const AuthWarningBanner(
                tone: AuthBannerTone.warning,
                message:
                    'Changing your password will immediately sign out all active sessions, including this device.',
              ),
              const SizedBox(height: 10),
                if (_error != null) ...[
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: cs.errorContainer.withValues(alpha: 0.35),
                      borderRadius: AniSurfaceStyle.panelBorderRadiusOf(context),
                      border: Border.all(
                        color: cs.error.withValues(alpha: 0.45),
                      ),
                    ),
                    child: Text(
                      _error!,
                      style: TextStyle(color: cs.error, fontSize: 12),
                    ),
                  ),
                  const SizedBox(height: 10),
                ],
                AniTextField(
                  controller: _currentCtrl,
                  labelText: 'Current password',
                  prefixIcon: Symbols.key,
                  isPassword: true,
                  validator: (val) => (val == null || val.isEmpty)
                      ? 'Current password is required'
                      : null,
                ),
                const SizedBox(height: 10),
                AniTextField(
                  controller: _newCtrl,
                  labelText: l10n.authNewPassword,
                  hintText: l10n.authPasswordMinHint,
                  prefixIcon: Symbols.lock,
                  isPassword: true,
                  suffix: const FieldRuleTooltipIcon(
                    message: AuthValidators.passwordRuleHint,
                  ),
                  validator: (val) => AuthValidators.validatePassword(val, l10n),
                ),
                const SizedBox(height: 10),
                AniTextField(
                  controller: _confirmCtrl,
                  labelText: l10n.authConfirmPassword,
                  prefixIcon: Symbols.check_circle,
                  isPassword: true,
                  onSubmitted: (_) => _isSubmitting ? null : _submit(),
                  validator: (val) {
                    if (val == null || val.isEmpty) {
                      return l10n.authConfirmPassword;
                    }
                    if (val != _newCtrl.text) {
                      return l10n.authPasswordsMismatch;
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 8),
                PasswordRequirementsChecklist(
                  controller: _newCtrl,
                  confirmController: _confirmCtrl,
                ),
                const SizedBox(height: 6),
                Align(
                  alignment: Alignment.centerLeft,
                  child: AniButton.ghost(
                    size: AniButtonSize.small,
                    icon: Symbols.mail,
                    label: 'Reset via Email OTP instead',
                    onPressed: _isSubmitting
                        ? null
                        : () {
                            AniDialog.pop<void>(context);
                            final uri = Uri(
                              path: AppRoutes.forgotPassword,
                              queryParameters: {'email': widget.email},
                            ).toString();
                            context.push(uri);
                          },
                  ),
                ),
              ],
            ),
          ),
        ),
    );
  }
}

class _PhoneVerificationDialog extends ConsumerStatefulWidget {
  const _PhoneVerificationDialog();

  @override
  ConsumerState<_PhoneVerificationDialog> createState() =>
      _PhoneVerificationDialogState();
}

class _PhoneVerificationDialogState
    extends ConsumerState<_PhoneVerificationDialog> {
  final _phoneCtrl = TextEditingController();
  final _codeCtrl = TextEditingController();
  bool _codeSent = false;
  bool _sending = false;
  bool _verifying = false;
  String? _statusMsg;
  String? _errorMsg;
  String? _deliveryStatus;

  @override
  void dispose() {
    _phoneCtrl.dispose();
    _codeCtrl.dispose();
    super.dispose();
  }

  Future<void> _sendCode() async {
    final phone = _phoneCtrl.text.trim();
    if (phone.length < 7) {
      setState(() => _errorMsg = 'Enter a valid phone number with country code (e.g. +15551234567).');
      return;
    }
    if (_sending) return;
    setState(() {
      _sending = true;
      _errorMsg = null;
      _statusMsg = null;
    });
    final res = await ref.read(authStateProvider.notifier).sendPhoneOtp(phone);
    if (!mounted) return;
    setState(() {
      _sending = false;
      _deliveryStatus = res.deliveryStatus;
      if (res.ok) {
        _codeSent = true;
        _statusMsg = res.message ?? 'SMS verification code sent.';
      } else {
        _errorMsg = res.error ?? 'Failed to send SMS code.';
      }
    });
    if (res.ok) {
      if (res.deliveryStatus == 'simulated') {
        InAppNotification.warning(
          context,
          res.message ?? 'SMS gateway is in dev simulation mode — check server console.',
        );
      } else {
        InAppNotification.success(
          context,
          res.message ?? 'SMS verification code sent.',
        );
      }
    } else {
      InAppNotification.error(
        context,
        'SMS delivery failed: ${res.error ?? 'Gateway error'}',
      );
    }
  }

  Future<void> _verifyCode() async {
    final code = _codeCtrl.text.trim();
    if (code.length != 6) {
      setState(() => _errorMsg = 'Enter the 6-digit SMS code.');
      return;
    }
    if (_verifying) return;
    setState(() {
      _verifying = true;
      _errorMsg = null;
    });
    final res = await ref
        .read(authStateProvider.notifier)
        .verifyPhoneOtp(_phoneCtrl.text.trim(), code);
    if (!mounted) return;
    if (res.ok) {
      InAppNotification.success(context, 'Phone number verified successfully.');
      Navigator.of(context).pop(true);
      return;
    }
    setState(() {
      _verifying = false;
      _errorMsg = res.error ?? 'Invalid SMS verification code.';
    });
    InAppNotification.error(context, res.error ?? 'SMS verification failed.');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return AniDialog(
      icon: Symbols.sms,
      title: 'Verify Phone Number',
      maxWidth: 420,
      actions: [
        AniButton.ghost(
          label: 'Cancel',
          onPressed: (_sending || _verifying) ? null : () => Navigator.of(context).pop(),
        ),
        if (!_codeSent)
          AniButton.primary(
            label: _sending ? 'Sending...' : 'Send SMS Code',
            icon: Symbols.send,
            isLoading: _sending,
            onPressed: _sending ? null : _sendCode,
          )
        else
          AniButton.primary(
            label: _verifying ? 'Verifying...' : 'Verify Phone',
            icon: Symbols.check_circle,
            isLoading: _verifying,
            onPressed: _verifying ? null : _verifyCode,
          ),
      ],
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Verify a phone number via SMS OTP for multi-factor recovery and alerts.',
            style: theme.textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant),
          ),
          const SizedBox(height: 12),
          AniTextField(
            controller: _phoneCtrl,
            labelText: 'Phone Number',
            hintText: '+15551234567',
            prefixIcon: Symbols.smartphone,
            readOnly: _codeSent,
            keyboardType: TextInputType.phone,
          ),
          if (_codeSent) ...[
            const SizedBox(height: 12),
            AniTextField(
              controller: _codeCtrl,
              labelText: '6-Digit SMS Code',
              hintText: '000000',
              prefixIcon: Symbols.pin,
              keyboardType: TextInputType.number,
              onSubmitted: (_) => _verifyCode(),
            ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                icon: const Icon(Symbols.refresh, size: 16),
                label: Text(_sending ? 'Resending...' : 'Resend SMS Code'),
                onPressed: (_sending || _verifying) ? null : _sendCode,
              ),
            ),
          ],
          if (_statusMsg != null) ...[
            const SizedBox(height: 8),
            Text(
              _statusMsg!,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: _deliveryStatus == 'simulated' ? Colors.amber : cs.primary,
              ),
            ),
          ],
          if (_errorMsg != null) ...[
            const SizedBox(height: 8),
            Text(
              _errorMsg!,
              style: TextStyle(fontSize: 12, color: cs.error),
            ),
          ],
        ],
      ),
    );
  }
}

class _EditProfileDialog extends ConsumerStatefulWidget {
  final String initialUsername;
  final String initialAvatarUrl;
  final String? initialCountryCode;

  const _EditProfileDialog({
    required this.initialUsername,
    required this.initialAvatarUrl,
    this.initialCountryCode,
  });

  @override
  ConsumerState<_EditProfileDialog> createState() => _EditProfileDialogState();
}

class _EditProfileDialogState extends ConsumerState<_EditProfileDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _usernameCtrl;
  late final TextEditingController _avatarCtrl;
  String? _selectedRegion;
  String? _uploadedAvatarPreview;
  bool _uploadingAvatar = false;
  bool _saving = false;
  String? _errorMsg;

  @override
  void initState() {
    super.initState();
    _usernameCtrl = TextEditingController(text: widget.initialUsername);
    _avatarCtrl = TextEditingController(text: widget.initialAvatarUrl);
    _selectedRegion = AniRegions.normalizeCode(widget.initialCountryCode);
    _uploadedAvatarPreview =
        widget.initialAvatarUrl.isNotEmpty ? widget.initialAvatarUrl : null;
  }

  @override
  void dispose() {
    _usernameCtrl.dispose();
    _avatarCtrl.dispose();
    super.dispose();
  }

  Future<void> _uploadPhoto() async {
    if (_uploadingAvatar || _saving) return;
    setState(() {
      _uploadingAvatar = true;
      _errorMsg = null;
    });
    final res = await pickAndUploadProfileAvatar(context, ref);
    if (!mounted) return;
    setState(() {
      _uploadingAvatar = false;
      if (res.ok && res.avatarUrl != null) {
        _uploadedAvatarPreview = res.avatarUrl;
        _avatarCtrl.text = res.avatarUrl!;
      } else if (res.error != null) {
        _errorMsg = res.error;
      }
    });
    if (res.ok) {
      InAppNotification.success(context, 'Profile picture uploaded.');
    } else if (res.error != null) {
      InAppNotification.error(context, res.error!);
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate() || _saving || _uploadingAvatar) return;
    final user = ref.read(currentUserProvider);
    final candidateUsername = _usernameCtrl.text.trim();
    final isChangingUsername = candidateUsername != widget.initialUsername;
    if (isChangingUsername && user != null && user.isUsernameCooldownActive) {
      final until = user.usernameNextChangeAt!.toLocal();
      setState(() {
        _errorMsg =
            'Username can only be changed once every 7 days (available ${until.year}-${until.month.toString().padLeft(2, '0')}-${until.day.toString().padLeft(2, '0')}).';
      });
      return;
    }

    setState(() {
      _saving = true;
      _errorMsg = null;
    });
    final res = await ref.read(authStateProvider.notifier).updateProfile(
          username: isChangingUsername ? candidateUsername : null,
          avatarUrl: _avatarCtrl.text.trim(),
          countryCode: _selectedRegion,
        );
    if (!mounted) return;
    if (res.ok) {
      InAppNotification.success(context, 'Profile updated successfully.');
      Navigator.of(context).pop(true);
      return;
    }
    setState(() {
      _saving = false;
      _errorMsg = res.error ?? 'Failed to update profile.';
    });
    InAppNotification.error(context, _errorMsg!);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final user = ref.watch(currentUserProvider);
    final cooldownUntil = user?.isUsernameCooldownActive == true
        ? user!.usernameNextChangeAt!.toLocal()
        : null;
    final cooldownText = cooldownUntil != null
        ? 'Username can be changed once every 7 days. Next change: ${cooldownUntil.year}-${cooldownUntil.month.toString().padLeft(2, '0')}-${cooldownUntil.day.toString().padLeft(2, '0')}.'
        : 'You can update your username once every 7 days.';

    return AniDialog(
      icon: Symbols.badge,
      title: 'Edit Profile',
      maxWidth: 440,
      actions: [
        AniButton.ghost(
          label: 'Cancel',
          onPressed: (_saving || _uploadingAvatar)
              ? null
              : () => Navigator.of(context).pop(),
        ),
        AniButton.primary(
          label: _saving ? 'Saving...' : 'Save Changes',
          icon: Symbols.check_circle,
          isLoading: _saving,
          onPressed: (_saving || _uploadingAvatar) ? null : _save,
        ),
      ],
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                UserAvatarBadge(
                  avatarUrl: _uploadedAvatarPreview ?? user?.avatarUrl,
                  username: _usernameCtrl.text.trim().isNotEmpty
                      ? _usernameCtrl.text.trim()
                      : widget.initialUsername,
                  size: 56,
                  borderColor: cs.primary.withValues(alpha: 0.45),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Profile Picture',
                        style: Theme.of(context)
                            .textTheme
                            .labelLarge
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 6),
                      AniButton.tonal(
                        size: AniButtonSize.small,
                        icon: Symbols.upload,
                        label: _uploadingAvatar ? 'Uploading...' : 'Upload Photo',
                        isLoading: _uploadingAvatar,
                        onPressed:
                            (_uploadingAvatar || _saving) ? null : _uploadPhoto,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            AniTextField(
              controller: _usernameCtrl,
              labelText: 'Username',
              hintText: 'Your display username',
              prefixIcon: Symbols.person,
              readOnly: cooldownUntil != null,
              validator: (v) {
                final clean = (v ?? '').trim();
                if (clean.length < 3) {
                  return 'Username must be at least 3 characters.';
                }
                if (!AuthValidators.isValidUsernameFormat(clean)) {
                  return 'Letters, numbers, _, ., and - only.';
                }
                return null;
              },
            ),
            const SizedBox(height: 6),
            Text(
              cooldownText,
              style: TextStyle(
                fontSize: 11,
                color: cooldownUntil != null
                    ? AppColors.adaptAccent(context, Colors.amber)
                    : cs.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            RegionDropdownField(
              value: _selectedRegion,
              onChanged: (code) => setState(() => _selectedRegion = code),
            ),
            const SizedBox(height: 12),
            AniTextField(
              controller: _avatarCtrl,
              labelText: 'Avatar Image URL (Optional)',
              hintText: 'https://example.com/avatar.png',
              prefixIcon: Symbols.image,
              keyboardType: TextInputType.url,
              onChanged: (v) {
                final clean = v.trim();
                setState(() {
                  _uploadedAvatarPreview = clean.isEmpty ? null : clean;
                });
              },
              validator: (v) {
                final clean = (v ?? '').trim();
                if (clean.isEmpty) return null;
                if (clean.startsWith('/media/')) return null;
                final uri = Uri.tryParse(clean);
                if (uri == null || !uri.hasScheme || !uri.hasAuthority) {
                  return 'Enter a valid HTTP/HTTPS or /media/ image URL.';
                }
                return null;
              },
            ),
            if (_errorMsg != null) ...[
              const SizedBox(height: 10),
              Text(_errorMsg!, style: TextStyle(fontSize: 12, color: cs.error)),
            ],
          ],
        ),
      ),
    );
  }
}

class _TwoFactorManagementDialog extends ConsumerStatefulWidget {
  const _TwoFactorManagementDialog();

  @override
  ConsumerState<_TwoFactorManagementDialog> createState() =>
      _TwoFactorManagementDialogState();
}

class _TwoFactorManagementDialogState
    extends ConsumerState<_TwoFactorManagementDialog> {
  bool _loading = true;
  bool _busy = false;
  bool _enabled = false;
  int _recoveryRemaining = 0;
  String? _maskedPhone;
  String? _secret;
  String? _qrDataUri;
  List<String> _recoveryCodes = const [];
  String? _errorMsg;
  bool _showDisableForm = false;

  final _confirmCodeCtrl = TextEditingController();
  final _disablePasswordCtrl = TextEditingController();
  final _disableCodeCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _loadStatus();
  }

  @override
  void dispose() {
    _confirmCodeCtrl.dispose();
    _disablePasswordCtrl.dispose();
    _disableCodeCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadStatus() async {
    setState(() {
      _loading = true;
      _errorMsg = null;
    });
    final res = await ref.read(authStateProvider.notifier).getTwoFactorStatus();
    if (!mounted) return;
    if (res.ok && res.data != null) {
      setState(() {
        _loading = false;
        _enabled = res.data!['is_two_factor_enabled'] as bool? ?? false;
        _recoveryRemaining = (res.data!['recovery_codes_remaining'] as num?)?.toInt() ?? 0;
        _maskedPhone = res.data!['masked_phone']?.toString();
      });
    } else {
      setState(() {
        _loading = false;
        _errorMsg = res.error ?? 'Failed to fetch 2FA status.';
      });
    }
  }

  Future<void> _startSetup() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _errorMsg = null;
    });
    final res = await ref.read(authStateProvider.notifier).setupTwoFactor();
    if (!mounted) return;
    if (res.ok && res.data != null) {
      setState(() {
        _busy = false;
        _secret = res.data!['secret']?.toString();
        _qrDataUri = res.data!['qr_code_data_uri']?.toString();
      });
    } else {
      setState(() {
        _busy = false;
        _errorMsg = res.error ?? 'Failed to start 2FA setup.';
      });
      InAppNotification.error(context, _errorMsg!);
    }
  }

  Future<void> _confirmSetup() async {
    final code = _confirmCodeCtrl.text.trim();
    if (code.length != 6) {
      setState(() => _errorMsg = 'Enter the 6-digit code from your authenticator app.');
      return;
    }
    if (_busy) return;
    setState(() {
      _busy = true;
      _errorMsg = null;
    });
    final res = await ref.read(authStateProvider.notifier).confirmTwoFactor(code);
    if (!mounted) return;
    if (res.ok) {
      setState(() {
        _busy = false;
        _enabled = true;
        _secret = null;
        _qrDataUri = null;
        _recoveryCodes = res.recoveryCodes;
        _recoveryRemaining = res.recoveryCodes.length;
      });
      InAppNotification.success(context, 'Two-factor authentication is now enabled.');
    } else {
      setState(() {
        _busy = false;
        _errorMsg = res.error ?? 'Verification code rejected.';
      });
      InAppNotification.error(context, _errorMsg!);
    }
  }

  Future<void> _regenerateCodes() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _errorMsg = null;
    });
    final res = await ref.read(authStateProvider.notifier).regenerateRecoveryCodes();
    if (!mounted) return;
    if (res.ok) {
      setState(() {
        _busy = false;
        _recoveryCodes = res.recoveryCodes;
        _recoveryRemaining = res.recoveryCodes.length;
      });
      InAppNotification.success(context, 'Issued 10 new backup recovery codes.');
    } else {
      setState(() {
        _busy = false;
        _errorMsg = res.error ?? 'Could not regenerate backup codes.';
      });
      InAppNotification.error(context, _errorMsg!);
    }
  }

  Future<void> _disable() async {
    if (_disablePasswordCtrl.text.isEmpty || _disableCodeCtrl.text.trim().length < 4) {
      setState(() => _errorMsg = 'Enter both your current password and a valid 2FA/backup code.');
      return;
    }
    if (_busy) return;
    setState(() {
      _busy = true;
      _errorMsg = null;
    });
    final res = await ref.read(authStateProvider.notifier).disableTwoFactor(
          password: _disablePasswordCtrl.text,
          code: _disableCodeCtrl.text.trim(),
        );
    if (!mounted) return;
    if (res.ok) {
      setState(() {
        _busy = false;
        _enabled = false;
        _showDisableForm = false;
        _recoveryCodes = const [];
        _recoveryRemaining = 0;
        _disablePasswordCtrl.clear();
        _disableCodeCtrl.clear();
      });
      InAppNotification.info(context, 'Two-factor authentication disabled.');
    } else {
      setState(() {
        _busy = false;
        _errorMsg = res.error ?? 'Failed to disable 2FA.';
      });
      InAppNotification.error(context, _errorMsg!);
    }
  }

  Uint8List? _decodeQrBytes() {
    final uri = _qrDataUri;
    if (uri == null || !uri.contains(',')) return null;
    try {
      return base64Decode(uri.split(',').last);
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final qrBytes = _decodeQrBytes();

    return AniDialog(
      icon: Symbols.verified_user,
      title: 'Two-Factor Authentication',
      maxWidth: 460,
      actions: [
        AniButton.ghost(
          label: 'Close',
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
        ),
      ],
      child: _loading
          ? const Padding(
              padding: EdgeInsets.symmetric(vertical: 28),
              child: Center(child: CircularProgressIndicator()),
            )
          : SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: (_enabled ? Colors.green : cs.primary).withValues(alpha: 0.1),
                      borderRadius: AniSurfaceStyle.panelBorderRadiusOf(context),
                      border: Border.all(
                        color: (_enabled ? Colors.green : cs.primary).withValues(alpha: 0.25),
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          _enabled ? Symbols.verified_user : Symbols.shield,
                          color: AppColors.adaptAccent(context, _enabled ? Colors.green : cs.primary),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _enabled ? '2FA Protection Active' : '2FA Currently Disabled',
                                style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                              ),
                              Text(
                                _enabled
                                    ? 'Recovery codes remaining: $_recoveryRemaining${_maskedPhone != null ? ' • SMS: $_maskedPhone' : ''}'
                                    : 'Protect sign-ins with an RFC 6238 authenticator app.',
                                style: theme.textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (_recoveryCodes.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    Text(
                      'Save Your Emergency Backup Codes',
                      style: theme.textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 6),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: cs.surfaceContainerHighest.withValues(alpha: 0.5),
                        borderRadius: AniSurfaceStyle.panelBorderRadiusOf(context),
                      ),
                      child: Wrap(
                        spacing: 10,
                        runSpacing: 6,
                        children: _recoveryCodes
                            .map((c) => SelectableText(
                                  c,
                                  style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
                                ))
                            .toList(),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Align(
                      alignment: Alignment.centerRight,
                      child: AniButton.tonal(
                        size: AniButtonSize.small,
                        icon: Symbols.content_copy,
                        label: 'Copy All Codes',
                        onPressed: () {
                          Clipboard.setData(ClipboardData(text: _recoveryCodes.join('\n')));
                          InAppNotification.success(context, 'Backup recovery codes copied.');
                        },
                      ),
                    ),
                  ],
                  if (!_enabled && _secret == null) ...[
                    const SizedBox(height: 16),
                    AniButton.primary(
                      icon: Symbols.qr_code_2,
                      label: _busy ? 'Generating Secret...' : 'Enable Authenticator 2FA',
                      isLoading: _busy,
                      onPressed: _busy ? null : _startSetup,
                    ),
                  ],
                  if (!_enabled && _secret != null) ...[
                    const SizedBox(height: 14),
                    if (qrBytes != null)
                      Center(
                        child: Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: AniSurfaceStyle.panelBorderRadiusOf(context),
                          ),
                          child: Image.memory(qrBytes, width: 170, height: 170),
                        ),
                      ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: SelectableText(
                            'Manual key: $_secret',
                            style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Copy setup secret',
                          icon: const Icon(Symbols.content_copy, size: 18),
                          onPressed: () {
                            Clipboard.setData(ClipboardData(text: _secret!));
                            InAppNotification.success(context, 'TOTP secret copied.');
                          },
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    AniTextField(
                      controller: _confirmCodeCtrl,
                      labelText: '6-Digit Verification Code',
                      hintText: '000000',
                      prefixIcon: Symbols.pin,
                      keyboardType: TextInputType.number,
                      onSubmitted: (_) => _confirmSetup(),
                    ),
                    const SizedBox(height: 12),
                    AniButton.primary(
                      icon: Symbols.check_circle,
                      label: _busy ? 'Activating...' : 'Confirm & Activate 2FA',
                      isLoading: _busy,
                      onPressed: _busy ? null : _confirmSetup,
                    ),
                  ],
                  if (_enabled) ...[
                    const SizedBox(height: 14),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        AniButton.tonal(
                          icon: Symbols.refresh,
                          label: _busy ? 'Working...' : 'Regenerate Backup Codes',
                          onPressed: _busy ? null : _regenerateCodes,
                        ),
                        AniButton.outline(
                          icon: Symbols.lock_open,
                          label: _showDisableForm ? 'Cancel Disable' : 'Disable 2FA',
                          onPressed: _busy
                              ? null
                              : () => setState(() {
                                    _showDisableForm = !_showDisableForm;
                                    _errorMsg = null;
                                  }),
                        ),
                      ],
                    ),
                    if (_showDisableForm) ...[
                      const SizedBox(height: 12),
                      AniTextField(
                        controller: _disablePasswordCtrl,
                        labelText: 'Current Password',
                        prefixIcon: Symbols.lock,
                        isPassword: true,
                      ),
                      const SizedBox(height: 10),
                      AniTextField(
                        controller: _disableCodeCtrl,
                        labelText: 'TOTP or Recovery Code',
                        hintText: '123456 or ABCD-EFGH',
                        prefixIcon: Symbols.pin,
                      ),
                      const SizedBox(height: 10),
                      AniButton.destructive(
                        icon: Symbols.lock_open,
                        label: _busy ? 'Disabling...' : 'Confirm Disable 2FA',
                        isLoading: _busy,
                        onPressed: _busy ? null : _disable,
                      ),
                    ],
                  ],
                  if (_errorMsg != null) ...[
                    const SizedBox(height: 10),
                    Text(_errorMsg!, style: TextStyle(fontSize: 12, color: cs.error)),
                  ],
                ],
              ),
            ),
    );
  }
}

class _TrustedDevicesDialog extends ConsumerStatefulWidget {
  const _TrustedDevicesDialog();

  @override
  ConsumerState<_TrustedDevicesDialog> createState() => _TrustedDevicesDialogState();
}

class _TrustedDevicesDialogState extends ConsumerState<_TrustedDevicesDialog> {
  bool _loading = true;
  bool _busy = false;
  List<Map<String, dynamic>> _devices = const [];
  String? _errorMsg;

  @override
  void initState() {
    super.initState();
    _loadDevices();
  }

  Future<void> _loadDevices() async {
    setState(() {
      _loading = true;
      _errorMsg = null;
    });
    final res = await ref.read(authStateProvider.notifier).listTrustedDevices();
    if (!mounted) return;
    if (res.ok) {
      setState(() {
        _loading = false;
        _devices = res.devices;
      });
    } else {
      setState(() {
        _loading = false;
        _errorMsg = res.error ?? 'Failed to load trusted devices.';
      });
    }
  }

  Future<void> _revokeOne(int deviceId) async {
    if (_busy) return;
    setState(() => _busy = true);
    final res = await ref.read(authStateProvider.notifier).revokeTrustedDevice(deviceId);
    if (!mounted) return;
    setState(() => _busy = false);
    if (res.ok) {
      InAppNotification.success(context, 'Trusted device revoked.');
      _loadDevices();
    } else {
      InAppNotification.error(context, res.error ?? 'Failed to revoke device.');
    }
  }

  Future<void> _revokeAll() async {
    if (_busy) return;
    setState(() => _busy = true);
    final res = await ref.read(authStateProvider.notifier).revokeAllTrustedDevices();
    if (!mounted) return;
    setState(() => _busy = false);
    if (res.ok) {
      InAppNotification.success(context, res.message ?? 'All trusted devices revoked.');
      _loadDevices();
    } else {
      InAppNotification.error(context, res.error ?? 'Failed to revoke devices.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return AniDialog(
      icon: Symbols.devices,
      title: 'Trusted Devices',
      maxWidth: 460,
      actions: [
        if (_devices.isNotEmpty)
          AniButton.destructive(
            label: 'Revoke All',
            size: AniButtonSize.small,
            onPressed: _busy ? null : _revokeAll,
          ),
        AniButton.ghost(
          label: 'Close',
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
      child: _loading
          ? const Padding(
              padding: EdgeInsets.symmetric(vertical: 28),
              child: Center(child: CircularProgressIndicator()),
            )
          : _errorMsg != null
              ? Text(_errorMsg!, style: TextStyle(color: cs.error))
              : _devices.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.symmetric(vertical: 18),
                      child: Text(
                        'No remembered trusted devices are registered for your account.',
                        style: theme.textTheme.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
                      ),
                    )
                  : ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 320),
                      child: ListView.separated(
                        shrinkWrap: true,
                        itemCount: _devices.length,
                        separatorBuilder: (_, _) => const Divider(height: 1),
                        itemBuilder: (_, idx) {
                          final d = _devices[idx];
                          final id = (d['id'] as num?)?.toInt() ?? 0;
                          final name = d['device_name']?.toString() ?? 'Unknown Device';
                          final ip = d['ip_address']?.toString() ?? 'Unknown IP';
                          final isCurrent = d['is_current'] as bool? ?? false;
                          return ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: Icon(
                              Symbols.devices,
                              color: isCurrent ? cs.primary : cs.onSurfaceVariant,
                            ),
                            title: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    name,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                if (isCurrent)
                                  Container(
                                    margin: const EdgeInsets.only(left: 6),
                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: cs.primary.withValues(alpha: 0.14),
                                      borderRadius: AniSurfaceStyle.badgeBorderRadiusOf(context),
                                    ),
                                    child: Text(
                                      'Current',
                                      style: TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w700,
                                        color: cs.primary,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                            subtitle: Text('IP: $ip'),
                            trailing: IconButton(
                              tooltip: 'Revoke device',
                              icon: Icon(Symbols.delete, color: cs.error, size: 20),
                              onPressed: _busy ? null : () => _revokeOne(id),
                            ),
                          );
                        },
                      ),
                    ),
    );
  }
}

class _ActiveSessionsDialog extends ConsumerStatefulWidget {
  const _ActiveSessionsDialog();

  @override
  ConsumerState<_ActiveSessionsDialog> createState() => _ActiveSessionsDialogState();
}

class _ActiveSessionsDialogState extends ConsumerState<_ActiveSessionsDialog> {
  int _tabIndex = 0;
  bool _loading = true;
  bool _busy = false;
  bool _isStaffCapped = false;
  int? _maxSessions;
  List<Map<String, dynamic>> _sessions = const [];
  List<Map<String, dynamic>> _events = const [];
  String? _errorMsg;

  @override
  void initState() {
    super.initState();
    _loadAll();
  }

  Future<void> _loadAll() async {
    setState(() {
      _loading = true;
      _errorMsg = null;
    });
    final sessRes = await ref.read(authStateProvider.notifier).listActiveSessions();
    final evtRes = await ref.read(authStateProvider.notifier).listSecurityEvents(limit: 40);
    if (!mounted) return;
    if (sessRes.ok) {
      setState(() {
        _loading = false;
        _sessions = sessRes.sessions;
        _isStaffCapped = sessRes.isStaffCapped;
        _maxSessions = sessRes.maxSessions;
        _events = evtRes.ok ? evtRes.events : const [];
      });
    } else {
      setState(() {
        _loading = false;
        _errorMsg = sessRes.error ?? 'Failed to load active sessions.';
      });
    }
  }

  Future<void> _revokeOne(int sessionId) async {
    if (_busy) return;
    setState(() => _busy = true);
    final res = await ref.read(authStateProvider.notifier).revokeActiveSession(sessionId);
    if (!mounted) return;
    setState(() => _busy = false);
    if (res.ok) {
      InAppNotification.success(context, 'Device session signed out.');
      _loadAll();
    } else {
      InAppNotification.error(context, res.error ?? 'Failed to sign out session.');
    }
  }

  Future<void> _revokeOthers() async {
    if (_busy) return;
    setState(() => _busy = true);
    final res = await ref.read(authStateProvider.notifier).revokeOtherSessions();
    if (!mounted) return;
    setState(() => _busy = false);
    if (res.ok) {
      InAppNotification.success(context, res.message ?? 'Signed out other devices.');
      _loadAll();
    } else {
      InAppNotification.error(context, res.error ?? 'Failed to sign out other devices.');
    }
  }

  IconData _deviceIcon(String type) {
    switch (type) {
      case 'android':
      case 'ios':
        return Symbols.smartphone;
      case 'windows':
      case 'macos':
      case 'linux':
        return Symbols.computer;
      case 'web':
        return Symbols.language;
      default:
        return Symbols.devices;
    }
  }

  String _formatTimestamp(String? raw) {
    if (raw == null || raw.isEmpty) return 'Unknown';
    final parsed = DateTime.tryParse(raw)?.toLocal();
    if (parsed == null) return raw;
    final mm = parsed.month.toString().padLeft(2, '0');
    final dd = parsed.day.toString().padLeft(2, '0');
    final hh = parsed.hour.toString().padLeft(2, '0');
    final min = parsed.minute.toString().padLeft(2, '0');
    return '${parsed.year}-$mm-$dd $hh:$min';
  }

  String _eventLabel(String eventType) {
    switch (eventType) {
      case 'login_success':
        return 'Signed in';
      case 'register_login':
        return 'Account registered';
      case 'new_device_login':
        return 'New device sign-in';
      case 'login_failed':
        return 'Failed sign-in attempt';
      case 'session_evicted':
        return 'Old staff session replaced';
      case 'session_revoked_user':
        return 'Signed out by you';
      case 'session_revoked_admin':
        return 'Signed out by admin';
      case 'logout':
        return 'Signed out';
      case 'reuse_detected_grace':
        return 'Concurrent retry ignored (grace)';
      case 'reuse_detected_family_revoked':
        return 'Token reuse blocked (device revoked)';
      case 'suspicious_ip_change':
        return 'Network subnet changed on refresh';
      case 'suspicious_velocity_alert':
        return 'Unusual login velocity alert';
      default:
        return eventType.replaceAll('_', ' ');
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final hasOtherSessions = _sessions.any((s) => !(s['is_current'] as bool? ?? false));

    return AniDialog(
      icon: Symbols.security,
      title: 'Active Sessions & Security Log',
      maxWidth: 540,
      actions: [
        if (_tabIndex == 0 && hasOtherSessions)
          AniButton.destructive(
            label: 'Sign Out Others',
            size: AniButtonSize.small,
            onPressed: _busy ? null : _revokeOthers,
          ),
        AniButton.ghost(
          label: 'Close',
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: AniButton(
                  label: 'Active Devices (${_sessions.length})',
                  size: AniButtonSize.small,
                  variant: _tabIndex == 0 ? AniButtonVariant.primary : AniButtonVariant.outline,
                  onPressed: () => setState(() => _tabIndex = 0),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: AniButton(
                  label: 'Security Log (${_events.length})',
                  size: AniButtonSize.small,
                  variant: _tabIndex == 1 ? AniButtonVariant.primary : AniButtonVariant.outline,
                  onPressed: () => setState(() => _tabIndex = 1),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: cs.surfaceContainerHighest.withValues(alpha: 0.45),
              borderRadius: AniSurfaceStyle.badgeBorderRadiusOf(context),
            ),
            child: Text(
              _isStaffCapped
                  ? 'Staff account policy: up to ${_maxSessions ?? 5} concurrent devices.'
                  : 'Member policy: unlimited concurrent devices, each logged and isolated.',
              style: theme.textTheme.labelSmall?.copyWith(color: cs.onSurfaceVariant),
            ),
          ),
          const SizedBox(height: 10),
          if (_loading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 28),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_errorMsg != null)
            Text(_errorMsg!, style: TextStyle(color: cs.error))
          else if (_tabIndex == 0)
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 320),
              child: _sessions.isEmpty
                  ? Text(
                      'No active sessions found.',
                      style: theme.textTheme.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
                    )
                  : ListView.separated(
                      shrinkWrap: true,
                      itemCount: _sessions.length,
                      separatorBuilder: (_, _) => const Divider(height: 1),
                      itemBuilder: (_, idx) {
                        final s = _sessions[idx];
                        final id = (s['id'] as num?)?.toInt() ?? 0;
                        final name = s['device_name']?.toString() ?? 'Unknown Device';
                        final type = s['device_type']?.toString() ?? 'unknown';
                        final ip = s['last_ip_address']?.toString() ?? s['ip_address']?.toString() ?? 'Unknown IP';
                        final lastUsed = _formatTimestamp(s['last_used_at']?.toString());
                        final isCurrent = s['is_current'] as bool? ?? false;
                        return ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: Icon(
                            _deviceIcon(type),
                            color: isCurrent ? cs.primary : cs.onSurfaceVariant,
                          ),
                          title: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  name,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              if (isCurrent)
                                Container(
                                  margin: const EdgeInsets.only(left: 6),
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: cs.primary.withValues(alpha: 0.14),
                                    borderRadius: AniSurfaceStyle.badgeBorderRadiusOf(context),
                                  ),
                                  child: Text(
                                    'This device',
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700,
                                      color: cs.primary,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          subtitle: Text('IP: $ip  |  Active: $lastUsed'),
                          trailing: isCurrent
                              ? null
                              : IconButton(
                                  tooltip: 'Sign out device',
                                  icon: Icon(Symbols.logout, color: cs.error, size: 20),
                                  onPressed: _busy ? null : () => _revokeOne(id),
                                ),
                        );
                      },
                    ),
            )
          else
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 320),
              child: _events.isEmpty
                  ? Text(
                      'No security events logged yet.',
                      style: theme.textTheme.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
                    )
                  : ListView.separated(
                      shrinkWrap: true,
                      itemCount: _events.length,
                      separatorBuilder: (_, _) => const Divider(height: 1),
                      itemBuilder: (_, idx) {
                        final ev = _events[idx];
                        final severity = ev['severity']?.toString() ?? 'info';
                        final color = severity == 'critical'
                            ? cs.error
                            : (severity == 'warning' ? Colors.amber.shade700 : cs.primary);
                        final device = ev['device_name']?.toString() ?? 'Unknown Device';
                        final ip = ev['ip_address']?.toString() ?? 'Unknown IP';
                        final ts = _formatTimestamp(ev['created_at']?.toString());
                        return ListTile(
                          contentPadding: EdgeInsets.zero,
                          dense: true,
                          leading: Icon(
                            severity == 'critical'
                                ? Symbols.gpp_bad
                                : (severity == 'warning' ? Symbols.warning : Symbols.verified_user),
                            color: color,
                            size: 20,
                          ),
                          title: Text(
                            _eventLabel(ev['event_type']?.toString() ?? ''),
                            style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
                          ),
                          subtitle: Text('$device  |  $ip  |  $ts'),
                        );
                      },
                    ),
            ),
        ],
      ),
    );
  }
}
