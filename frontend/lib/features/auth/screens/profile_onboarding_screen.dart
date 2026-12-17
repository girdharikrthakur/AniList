import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/constants/app_spacing.dart';
import 'package:anitrack/core/constants/regions.dart';
import 'package:anitrack/core/l10n/app_locale.dart';
import 'package:anitrack/core/router/routes.dart';
import 'package:anitrack/features/auth/providers/auth_state_provider.dart';
import 'package:anitrack/features/auth/screens/register_screen.dart';
import 'package:anitrack/features/auth/utils/auth_validators.dart';
import 'package:anitrack/features/auth/widgets/auth_feedback_widgets.dart';
import 'package:anitrack/features/auth/widgets/profile_setup_fields.dart';
import 'package:anitrack/shared/design_system/design_system.dart';
import 'package:anitrack/shared/widgets/glass_container.dart';

/// Post-OTP / post-OAuth account completion step where new users upload a profile
/// picture, confirm their handle, and pick their region before entering the app.
class ProfileOnboardingScreen extends ConsumerStatefulWidget {
  const ProfileOnboardingScreen({super.key});

  @override
  ConsumerState<ProfileOnboardingScreen> createState() =>
      _ProfileOnboardingScreenState();
}

class _ProfileOnboardingScreenState
    extends ConsumerState<ProfileOnboardingScreen> {
  final _formKey = GlobalKey<FormState>();
  final _usernameCtrl = TextEditingController();

  String? _initialUsername;
  String? _avatarUrl;
  String? _selectedRegion;
  String? _regionError;
  String? _submitError;
  bool _uploadingAvatar = false;
  bool _saving = false;

  FieldAvailability _usernameStatus = FieldAvailability.idle;
  String? _usernameMessage;
  Timer? _usernameDebounce;
  CancelToken? _usernameCancelToken;

  @override
  void initState() {
    super.initState();
    final user = ref.read(currentUserProvider);
    _initialUsername = user?.username;
    _avatarUrl = user?.avatarUrl;
    _selectedRegion = AniRegions.normalizeCode(user?.countryCode);
    if (user != null) {
      _usernameCtrl.text = user.username;
    }
    _usernameCtrl.addListener(_onUsernameChanged);
  }

  @override
  void dispose() {
    _usernameDebounce?.cancel();
    _usernameCancelToken?.cancel();
    _usernameCtrl.removeListener(_onUsernameChanged);
    _usernameCtrl.dispose();
    super.dispose();
  }

  void _onUsernameChanged() {
    final text = _usernameCtrl.text.trim();
    _usernameDebounce?.cancel();
    _usernameCancelToken?.cancel();

    if (text.isEmpty || text == _initialUsername) {
      setState(() {
        _usernameStatus = FieldAvailability.idle;
        _usernameMessage = null;
      });
      return;
    }

    if (text.length < 3 || text.length > 50 || text.contains(RegExp(r'\s'))) {
      setState(() {
        _usernameStatus = FieldAvailability.invalid;
        _usernameMessage = 'Username must be 3-50 non-whitespace characters.';
      });
      return;
    }

    if (!AuthValidators.isValidUsernameFormat(text)) {
      setState(() {
        _usernameStatus = FieldAvailability.invalid;
        _usernameMessage =
            'Only letters, numbers, underscores, periods, and hyphens are allowed.';
      });
      return;
    }

    setState(() {
      _usernameStatus = FieldAvailability.checking;
      _usernameMessage = null;
    });

    _usernameDebounce = Timer(const Duration(milliseconds: 450), () async {
      final token = CancelToken();
      _usernameCancelToken = token;
      final res = await ref
          .read(authStateProvider.notifier)
          .checkUsernameAvailability(text, cancelToken: token);
      if (!token.isCancelled &&
          mounted &&
          _usernameCtrl.text.trim() == text) {
        setState(() {
          _usernameStatus = res.available
              ? FieldAvailability.available
              : FieldAvailability.unavailable;
          _usernameMessage = res.message;
        });
      }
    });
  }

  Future<void> _pickAndUploadAvatar() async {
    if (_uploadingAvatar || _saving) return;
    setState(() => _uploadingAvatar = true);
    final res = await pickAndUploadProfileAvatar(context, ref);
    if (!mounted) return;
    setState(() {
      _uploadingAvatar = false;
      if (res.ok) {
        _avatarUrl = res.avatarUrl;
      }
    });
    if (res.ok) {
      InAppNotification.success(context, 'Profile picture uploaded.');
    } else if (res.error != null) {
      InAppNotification.error(context, res.error!);
    }
  }

  Future<void> _finishSetup() async {
    if (_saving || _uploadingAvatar) return;
    setState(() {
      _regionError = null;
      _submitError = null;
    });

    if (!_formKey.currentState!.validate()) return;
    if (_usernameStatus == FieldAvailability.unavailable ||
        _usernameStatus == FieldAvailability.invalid) {
      InAppNotification.error(
        context,
        _usernameMessage ?? 'Please choose an available username.',
      );
      return;
    }
    if (_selectedRegion == null || _selectedRegion!.isEmpty) {
      setState(() => _regionError = 'Please select your region to continue.');
      return;
    }

    setState(() => _saving = true);
    final newUsername = _usernameCtrl.text.trim();
    final res = await ref.read(authStateProvider.notifier).updateProfile(
          username: newUsername != _initialUsername ? newUsername : null,
          countryCode: _selectedRegion,
          profileCompleted: true,
        );
    if (!mounted) return;
    setState(() => _saving = false);

    if (res.ok) {
      InAppNotification.success(context, 'Profile setup complete.');
      context.go(AppRoutes.discover);
    } else {
      setState(() => _submitError = res.error ?? 'Failed to complete setup.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final user = ref.watch(currentUserProvider);
    final previewName =
        _usernameCtrl.text.trim().isNotEmpty ? _usernameCtrl.text.trim() : (user?.username ?? 'U');

    return Scaffold(
      appBar: AppBar(
        title: const Text('Complete Your Profile'),
        actions: [
          AniButton.ghost(
            size: AniButtonSize.small,
            icon: Symbols.logout,
            label: 'Sign Out',
            onPressed: () async {
              await ref.read(authStateProvider.notifier).logout();
              if (context.mounted) {
                context.go(AppRoutes.login);
              }
            },
          ),
        ],
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          return SingleChildScrollView(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.lg,
              vertical: AppSpacing.xl,
            ),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: (constraints.maxHeight - AppSpacing.xl * 2)
                    .clamp(0.0, double.infinity),
              ),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    maxWidth: AppDimensions.authCardMaxWidth,
                  ),
                  child: GlassContainer(
                    padding: const EdgeInsets.all(AppSpacing.xl),
                    child: Form(
                      key: _formKey,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            context.l10n.onboardingPersonalizeTitle,
                            style: theme.textTheme.headlineSmall?.copyWith(
                              fontWeight: FontWeight.bold,
                              letterSpacing: -0.2,
                            ),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 6),
                          Text(
                            context.l10n.onboardingPersonalizeSubtitle,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: cs.onSurfaceVariant,
                            ),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 22),

                          // Profile Picture Upload
                          Center(
                            child: Column(
                              children: [
                                Stack(
                                  alignment: Alignment.bottomRight,
                                  children: [
                                    UserAvatarBadge(
                                      avatarUrl: _avatarUrl ?? user?.avatarUrl,
                                      username: previewName,
                                      size: 84,
                                      borderColor: cs.primary.withValues(alpha: 0.6),
                                    ),
                                    Material(
                                      color: cs.primary,
                                      shape: const CircleBorder(),
                                      child: InkWell(
                                        onTap: _uploadingAvatar
                                            ? null
                                            : _pickAndUploadAvatar,
                                        customBorder: const CircleBorder(),
                                        child: Padding(
                                          padding: const EdgeInsets.all(7),
                                          child: _uploadingAvatar
                                              ? SizedBox(
                                                  width: 16,
                                                  height: 16,
                                                  child: CircularProgressIndicator(
                                                    strokeWidth: 2,
                                                    color: cs.onPrimary,
                                                  ),
                                                )
                                              : Icon(
                                                  Symbols.photo_camera,
                                                  size: 16,
                                                  color: cs.onPrimary,
                                                ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                AniButton.tonal(
                                  size: AniButtonSize.small,
                                  icon: Symbols.upload,
                                  label: _uploadingAvatar
                                      ? 'Uploading...'
                                      : (_avatarUrl != null
                                          ? 'Change Photo'
                                          : 'Upload Photo'),
                                  isLoading: _uploadingAvatar,
                                  onPressed: _uploadingAvatar
                                      ? null
                                      : _pickAndUploadAvatar,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 20),

                          if (_submitError != null) ...[
                            AuthWarningBanner(
                              message: _submitError!,
                              tone: AuthBannerTone.error,
                            ),
                            const SizedBox(height: 14),
                          ],

                          // Username
                          AniTextField(
                            controller: _usernameCtrl,
                            labelText: context.l10n.authUsername,
                            hintText: 'Choose your handle',
                            prefixIcon: Symbols.alternate_email,
                            suffix: switch (_usernameStatus) {
                              FieldAvailability.checking => const Padding(
                                  padding: EdgeInsets.all(10),
                                  child: SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(strokeWidth: 2),
                                  ),
                                ),
                              FieldAvailability.available => const Icon(
                                  Symbols.check_circle,
                                  size: 18,
                                  color: Colors.green,
                                ),
                              FieldAvailability.unavailable ||
                              FieldAvailability.invalid =>
                                Icon(Symbols.warning, size: 18, color: cs.error),
                              FieldAvailability.idle => null,
                            },
                            validator: (val) {
                              final clean = (val ?? '').trim();
                              if (clean.length < 3 || clean.length > 50) {
                                return 'Username must be 3-50 characters.';
                              }
                              if (!AuthValidators.isValidUsernameFormat(clean)) {
                                return 'Letters, numbers, _, ., and - only.';
                              }
                              return null;
                            },
                          ),
                          if (_usernameMessage != null &&
                              _usernameMessage!.isNotEmpty) ...[
                            const SizedBox(height: 6),
                            Text(
                              _usernameMessage!,
                              style: TextStyle(
                                fontSize: 11.5,
                                color: _usernameStatus == FieldAvailability.available
                                    ? Colors.green
                                    : cs.error,
                              ),
                            ),
                          ] else ...[
                            const SizedBox(height: 6),
                            Text(
                              'After setup, you can change your username once every 7 days.',
                              style: theme.textTheme.bodySmall?.copyWith(
                                fontSize: 11,
                                color: cs.onSurfaceVariant,
                              ),
                            ),
                          ],
                          const SizedBox(height: 16),

                          // Region Picker
                          RegionDropdownField(
                            value: _selectedRegion,
                            errorText: _regionError,
                            onChanged: (code) {
                              setState(() {
                                _selectedRegion = code;
                                _regionError = null;
                              });
                            },
                          ),
                          const SizedBox(height: 22),

                          AniButton.primary(
                            label: _saving
                                ? context.l10n.onboardingSavingSetup
                                : context.l10n.onboardingFinishContinue,
                            icon: Symbols.check_circle,
                            size: AniButtonSize.large,
                            isFullWidth: true,
                            isLoading: _saving,
                            onPressed: (_saving || _uploadingAvatar)
                                ? null
                                : _finishSetup,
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
