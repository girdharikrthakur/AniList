import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/l10n/app_locale.dart';
import 'package:anitrack/core/router/routes.dart';
import 'package:anitrack/features/auth/providers/auth_state_provider.dart';
import 'package:anitrack/shared/design_system/design_system.dart';
import 'package:anitrack/shared/widgets/glass_container.dart';

/// Handles `anitrack://oauth/anilist/callback?code=...&state=...` redirect completion
/// for both initial AniList sign-in and account linking.
class AniListOAuthCallbackScreen extends ConsumerStatefulWidget {
  final String? code;
  final String? stateParam;
  final String? errorParam;
  final String? errorDescription;

  const AniListOAuthCallbackScreen({
    super.key,
    this.code,
    this.stateParam,
    this.errorParam,
    this.errorDescription,
  });

  @override
  ConsumerState<AniListOAuthCallbackScreen> createState() =>
      _AniListOAuthCallbackScreenState();
}

class _AniListOAuthCallbackScreenState
    extends ConsumerState<AniListOAuthCallbackScreen> {
  String? _errorMessage;
  bool _processing = true;

  @override
  void initState() {
    super.initState();
    Future.microtask(_processCallback);
  }

  Future<void> _processCallback() async {
    if (!mounted) return;
    if (widget.errorParam != null && widget.errorParam!.isNotEmpty) {
      setState(() {
        _processing = false;
        _errorMessage = widget.errorDescription?.trim().isNotEmpty == true
            ? widget.errorDescription!.trim()
            : 'AniList authorization failed (${widget.errorParam}).';
      });
      return;
    }

    final code = widget.code?.trim() ?? '';
    final stateParam = widget.stateParam?.trim() ?? '';
    if (code.isEmpty || stateParam.isEmpty) {
      setState(() {
        _processing = false;
        _errorMessage =
            'Missing AniList authorization code or CSRF state parameter.';
      });
      return;
    }

    final notifier = ref.read(authStateProvider.notifier);
    final currentlyAuthed = ref.read(authStateProvider) is Authenticated;

    if (currentlyAuthed) {
      final linkRes = await notifier.linkAniListAccount(
        code: code,
        state: stateParam,
      );
      if (!mounted) return;
      if (linkRes.ok) {
        ref.invalidate(anilistLinkStatusProvider);
        InAppNotification.success(
          context,
          'AniList account linked successfully.',
        );
        context.go(AppRoutes.profile);
      } else {
        setState(() {
          _processing = false;
          _errorMessage = linkRes.error ?? 'Failed to link AniList account.';
        });
      }
      return;
    }

    final result = await notifier.completeAniListOAuthCallback(
      code: code,
      state: stateParam,
    );
    if (!mounted) return;
    if (result.ok) {
      ref.invalidate(anilistLinkStatusProvider);
      InAppNotification.success(context, 'Signed in with AniList.');
      final user = ref.read(currentUserProvider);
      if (user != null && !user.profileCompleted) {
        context.go(AppRoutes.onboarding);
      } else {
        context.go(AppRoutes.discover);
      }
      return;
    }

    if (result.challenge != null) {
      setState(() {
        _processing = false;
        _errorMessage =
            'Two-Factor Authentication is enabled on your account. Please complete verification on the Sign-In screen.';
      });
      return;
    }

    setState(() {
      _processing = false;
      _errorMessage = result.error ?? 'AniList sign-in failed.';
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: GlassContainer(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    _processing ? Symbols.sync : Symbols.error_outline,
                    size: 42,
                    color: _processing
                        ? colorScheme.primary
                        : colorScheme.error,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    _processing
                        ? context.l10n.anilistCompletingSignIn
                        : context.l10n.anilistConnectionIssue,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                  if (_processing) ...[
                    Text(
                      'Exchanging authorization code and verifying your AniList profile...',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 16),
                    const LinearProgressIndicator(),
                  ] else ...[
                    Text(
                      _errorMessage ?? 'Unable to complete AniList sign-in.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 18),
                    AniButton.primary(
                      label: context.l10n.anilistReturnToSignIn,
                      icon: Symbols.arrow_back,
                      isFullWidth: true,
                      onPressed: () => context.go(AppRoutes.login),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
