import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';

import 'package:anitrack/core/router/routes.dart';
import 'package:anitrack/core/theme/app_transitions.dart';
import 'package:anitrack/features/auth/providers/auth_state_provider.dart';
import 'package:anitrack/features/auth/widgets/profile_setup_fields.dart';
import 'package:anitrack/features/profile/widgets/avatar_emblems.dart';
import 'package:anitrack/shared/design_system/design_system.dart';
import 'package:anitrack/shared/widgets/ani_network_image.dart';

/// Modal dialog allowing the user to upload a validated profile image, pick from
/// previously uploaded photos, or apply 10 two-tone minimalist anime vector emblems
/// plus supporter-exclusive animated golden emblems.
class AvatarPickerDialog extends ConsumerStatefulWidget {
  const AvatarPickerDialog({super.key});

  static Future<void> show(BuildContext context) {
    return showAniDialog<void>(
      context: context,
      builder: (_) => const AvatarPickerDialog(),
    );
  }

  @override
  ConsumerState<AvatarPickerDialog> createState() => _AvatarPickerDialogState();
}

class _AvatarPickerDialogState extends ConsumerState<AvatarPickerDialog>
    with SingleTickerProviderStateMixin {
  bool _isBusy = false;
  String? _activePresetKey;
  String? _activeHistoryUrl;
  String? _uploadWarning;
  late final AnimationController _goldController;

  @override
  void initState() {
    super.initState();
    _goldController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2600),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    if (disableAnimations) {
      if (_goldController.isAnimating) {
        _goldController.stop();
      }
      _goldController.value = 0.35;
    } else if (!_goldController.isAnimating) {
      _goldController.repeat();
    }
  }

  @override
  void dispose() {
    _goldController.dispose();
    super.dispose();
  }

  Future<Uint8List?> _renderPresetPng(
    AvatarEmblemPreset preset, {
    bool isGolden = false,
  }) async {
    const dim = 256.0;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    EmblemPresetPainter(
      preset: preset,
      isGolden: isGolden,
      animationProgress: isGolden ? 0.35 : 0.0,
    ).paint(canvas, const Size(dim, dim));
    final picture = recorder.endRecording();
    final img = await picture.toImage(dim.toInt(), dim.toInt());
    final byteData = await img.toByteData(format: ui.ImageByteFormat.png);
    img.dispose();
    picture.dispose();
    return byteData?.buffer.asUint8List();
  }

  Future<void> _uploadCustomFile() async {
    if (_isBusy) return;
    setState(() {
      _isBusy = true;
      _activePresetKey = null;
      _activeHistoryUrl = null;
      _uploadWarning = null;
    });
    final res = await pickAndUploadProfileAvatar(context, ref);
    if (!mounted) return;
    setState(() => _isBusy = false);
    if (res.ok) {
      InAppNotification.success(context, 'Profile picture updated.');
      Navigator.of(context).pop();
    } else if (res.error != null) {
      setState(() => _uploadWarning = res.error);
      InAppNotification.warning(context, res.error!);
    }
  }

  Future<void> _applySavedAvatar(String url) async {
    if (_isBusy) return;
    setState(() {
      _isBusy = true;
      _activeHistoryUrl = url;
      _activePresetKey = null;
      _uploadWarning = null;
    });
    final res = await ref.read(authStateProvider.notifier).updateProfile(
          avatarUrl: url,
        );
    if (!mounted) return;
    setState(() {
      _isBusy = false;
      _activeHistoryUrl = null;
    });
    if (res.ok) {
      InAppNotification.success(context, 'Profile picture updated.');
      Navigator.of(context).pop();
    } else {
      final msg = res.error ?? 'Failed to apply selected avatar.';
      setState(() => _uploadWarning = msg);
      InAppNotification.warning(context, msg);
    }
  }

  Future<void> _deleteSavedAvatar(String url) async {
    if (_isBusy) return;
    setState(() {
      _isBusy = true;
      _uploadWarning = null;
    });
    final res = await ref.read(authStateProvider.notifier).deleteSavedAvatar(url);
    if (!mounted) return;
    setState(() => _isBusy = false);
    if (res.ok) {
      InAppNotification.info(context, 'Removed old uploaded profile picture.');
    } else {
      InAppNotification.warning(
        context,
        res.error ?? 'Could not remove saved avatar.',
      );
    }
  }

  Future<void> _applyPreset(
    AvatarEmblemPreset preset, {
    bool isGolden = false,
    bool canUseSupporter = false,
  }) async {
    if (isGolden && !canUseSupporter) {
      InAppNotification.info(
        context,
        'Golden animated emblems are exclusive to AniTrack App Supporters (coming soon).',
      );
      return;
    }
    if (_isBusy) return;
    final key = '${isGolden ? 'gold_' : ''}${preset.id}';
    setState(() {
      _isBusy = true;
      _activePresetKey = key;
      _activeHistoryUrl = null;
      _uploadWarning = null;
    });
    final bytes = await _renderPresetPng(preset, isGolden: isGolden);
    if (bytes == null || !mounted) {
      if (mounted) {
        setState(() {
          _isBusy = false;
          _activePresetKey = null;
        });
        InAppNotification.error(context, 'Could not generate avatar image.');
      }
      return;
    }

    final uploadRes = await ref.read(authStateProvider.notifier).uploadAvatar(
          bytes: bytes,
          filename: 'emblem_$key.png',
        );
    if (!mounted) return;
    setState(() {
      _isBusy = false;
      _activePresetKey = null;
    });

    if (uploadRes.ok) {
      InAppNotification.success(
        context,
        isGolden
            ? 'Avatar set to Golden ${preset.label}.'
            : 'Avatar set to ${preset.label}.',
      );
      Navigator.of(context).pop();
    } else {
      final msg = uploadRes.error ?? 'Failed to save avatar.';
      setState(() => _uploadWarning = msg);
      InAppNotification.warning(context, msg);
    }
  }

  Future<void> _resetToMonogram() async {
    if (_isBusy) return;
    setState(() {
      _isBusy = true;
      _uploadWarning = null;
    });
    final res = await ref.read(authStateProvider.notifier).updateProfile(
          avatarUrl: '',
        );
    if (!mounted) return;
    setState(() => _isBusy = false);
    if (res.ok) {
      InAppNotification.info(context, 'Reset profile picture to monogram.');
      Navigator.of(context).pop();
    } else {
      InAppNotification.error(context, res.error ?? 'Failed to reset avatar.');
    }
  }

  List<String> _resolveSavedAvatars(
    String? currentAvatarUrl,
    List<String> history,
  ) {
    final result = <String>[];
    final seen = <String>{};
    void addIfCustom(String? raw) {
      final cleaned = raw?.trim() ?? '';
      if (cleaned.isEmpty || !seen.add(cleaned)) return;
      result.add(cleaned);
    }

    for (final url in history) {
      addIfCustom(url);
    }
    if (currentAvatarUrl != null &&
        currentAvatarUrl.isNotEmpty &&
        !currentAvatarUrl.contains('emblem_')) {
      addIfCustom(currentAvatarUrl);
    }
    return result;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final currentUser = ref.watch(currentUserProvider);

    if (currentUser == null) {
      return AniDialog(
        icon: Symbols.account_circle,
        title: 'Sign In to Customize Avatar',
        maxWidth: 380,
        actions: [
          AniButton.ghost(
            label: 'Cancel',
            onPressed: () => Navigator.of(context).pop(),
          ),
          AniButton.primary(
            label: 'Sign In',
            icon: Symbols.login,
            onPressed: () {
              Navigator.of(context).pop();
              context.push(AppRoutes.login);
            },
          ),
        ],
        child: Text(
          'Sign in to your AniTrack account to upload a profile picture or choose a custom emblem.',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: cs.onSurfaceVariant,
          ),
        ),
      );
    }

    final hasAvatar =
        currentUser.avatarUrl != null && currentUser.avatarUrl!.trim().isNotEmpty;
    final savedAvatars = _resolveSavedAvatars(
      currentUser.avatarUrl,
      currentUser.avatarHistory,
    );

    return AniDialog(
      icon: Symbols.add_a_photo,
      title: 'Change Profile Picture',
      maxWidth: 440,
      actions: [
        if (hasAvatar)
          AniButton.ghost(
            label: 'Reset Monogram',
            icon: Symbols.restart_alt,
            onPressed: _isBusy ? null : _resetToMonogram,
          ),
        AniButton.ghost(
          label: 'Close',
          onPressed: _isBusy ? null : () => Navigator.of(context).pop(),
        ),
      ],
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                UserAvatarBadge(
                  avatarUrl: currentUser.avatarUrl,
                  username: currentUser.username,
                  size: 48,
                  borderColor: cs.primary.withValues(alpha: 0.6),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        currentUser.username,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 1),
                      Text(
                        'Upload a photo or pick an anime emblem below.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontSize: 11.5,
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            AniButton.primary(
              icon: Symbols.upload_file,
              label:
                  _isBusy && _activePresetKey == null && _activeHistoryUrl == null
                      ? 'Uploading...'
                      : 'Upload Photo from Device',
              isLoading:
                  _isBusy && _activePresetKey == null && _activeHistoryUrl == null,
              onPressed: _isBusy ? null : _uploadCustomFile,
            ),
            const SizedBox(height: 5),
            Text(
              kProfileAvatarRulesLabel,
              textAlign: TextAlign.center,
              style: theme.textTheme.labelSmall?.copyWith(
                fontSize: 10.5,
                color: cs.onSurfaceVariant,
              ),
            ),
            if (_uploadWarning != null) ...[
              const SizedBox(height: 8),
              Container(
                key: const Key('avatar_upload_warning_banner'),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                decoration: BoxDecoration(
                  color: cs.errorContainer.withValues(alpha: 0.65),
                  borderRadius: AniSurfaceStyle.panelBorderRadiusOf(context),
                  border: Border.all(color: cs.error.withValues(alpha: 0.45)),
                ),
                child: Row(
                  children: [
                    Icon(Symbols.warning, size: 16, color: cs.error),
                    const SizedBox(width: 7),
                    Expanded(
                      child: Text(
                        _uploadWarning!,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: cs.onErrorContainer,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            if (savedAvatars.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(
                'Previously Uploaded',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: cs.onSurfaceVariant,
                  fontWeight: FontWeight.w700,
                  fontSize: 11.5,
                ),
              ),
              const SizedBox(height: 6),
              SizedBox(
                height: 48,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: savedAvatars.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (context, idx) {
                    final url = savedAvatars[idx];
                    final isCurrent = currentUser.avatarUrl?.trim() == url;
                    final isApplying = _isBusy && _activeHistoryUrl == url;
                    return Stack(
                      clipBehavior: Clip.none,
                      children: [
                        InkWell(
                          onTap: _isBusy ? null : () => _applySavedAvatar(url),
                          borderRadius: BorderRadius.circular(24),
                          child: Container(
                            width: 44,
                            height: 44,
                            padding: const EdgeInsets.all(2),
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: isCurrent
                                    ? cs.primary
                                    : cs.outlineVariant.withValues(alpha: 0.35),
                                width: isCurrent ? 2 : 1,
                              ),
                            ),
                            child: ClipOval(
                              child: isApplying
                                  ? const Padding(
                                      padding: EdgeInsets.all(8),
                                      child: CircularProgressIndicator(strokeWidth: 2),
                                    )
                                  : AniNetworkImage(
                                      imageUrl: url,
                                      memCacheWidth: 128,
                                      fit: BoxFit.cover,
                                      showRetryOnError: false,
                                    ),
                            ),
                          ),
                        ),
                        Positioned(
                          right: -2,
                          top: -2,
                          child: Tooltip(
                            message: 'Delete photo',
                            child: InkWell(
                              onTap: _isBusy ? null : () => _deleteSavedAvatar(url),
                              customBorder: const CircleBorder(),
                              child: Container(
                                width: 16,
                                height: 16,
                                decoration: BoxDecoration(
                                  color: cs.surface,
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: cs.outlineVariant.withValues(alpha: 0.6),
                                  ),
                                ),
                                child: Icon(
                                  Symbols.close,
                                  size: 11,
                                  color: cs.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ],
            const SizedBox(height: 10),
            Text(
              'Anime Vector Emblems',
              style: theme.textTheme.labelMedium?.copyWith(
                color: cs.onSurfaceVariant,
                fontWeight: FontWeight.w700,
                fontSize: 11.5,
              ),
            ),
            const SizedBox(height: 6),
            _buildEmblemGrid(
              context,
              key: const Key('standard_emblems_grid'),
              isGolden: false,
              canUseSupporter: true,
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                const Icon(
                  Symbols.diamond,
                  size: 14,
                  color: Color(0xFFF59E0B),
                ),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(
                    'Golden Supporter Emblems',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: cs.onSurface,
                      fontWeight: FontWeight.w800,
                      fontSize: 11.5,
                    ),
                  ),
                ),
                Container(
                  key: const Key('supporter_emblems_badge'),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF59E0B).withValues(alpha: 0.16),
                    borderRadius: AniSurfaceStyle.badgeBorderRadiusOf(context),
                    border: Border.all(
                      color: const Color(0xFFF59E0B).withValues(alpha: 0.48),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (!currentUser.canUseSupporterEmblems) ...[
                        const Icon(
                          Symbols.lock,
                          size: 10.5,
                          color: Color(0xFFF59E0B),
                        ),
                        const SizedBox(width: 3),
                      ],
                      const Text(
                        'App Supporter',
                        style: TextStyle(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFFD97706),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            _buildEmblemGrid(
              context,
              key: const Key('golden_supporter_emblems_grid'),
              isGolden: true,
              canUseSupporter: currentUser.canUseSupporterEmblems,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmblemGrid(
    BuildContext context, {
    required Key key,
    required bool isGolden,
    required bool canUseSupporter,
  }) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final tileRadius = AniSurfaceStyle.panelBorderRadiusOf(context);
    final isLocked = isGolden && !canUseSupporter;

    return GridView.builder(
      key: key,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 5,
        mainAxisSpacing: 6,
        crossAxisSpacing: 6,
        childAspectRatio: 0.96,
      ),
      itemCount: kAvatarEmblemPresets.length,
      itemBuilder: (context, index) {
        final preset = kAvatarEmblemPresets[index];
        final activeKey = '${isGolden ? 'gold_' : ''}${preset.id}';
        final isUploadingThis = _isBusy && _activePresetKey == activeKey;
        final borderColor = isGolden
            ? const Color(0xFFF59E0B).withValues(alpha: isLocked ? 0.35 : 0.65)
            : cs.outlineVariant.withValues(alpha: 0.28);
        final fillColor = isGolden
            ? const Color(0xFF451A03).withValues(alpha: 0.14)
            : cs.surfaceContainerHighest.withValues(alpha: 0.35);

        return Material(
          key: Key('${isGolden ? 'golden' : 'standard'}_emblem_tile_${preset.id}'),
          color: fillColor,
          borderRadius: tileRadius,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: _isBusy
                ? null
                : () => _applyPreset(
                      preset,
                      isGolden: isGolden,
                      canUseSupporter: canUseSupporter,
                    ),
            child: Container(
              padding: const EdgeInsets.symmetric(
                horizontal: 3,
                vertical: 5,
              ),
              decoration: BoxDecoration(
                borderRadius: tileRadius,
                border: Border.all(color: borderColor),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Stack(
                    clipBehavior: Clip.none,
                    alignment: Alignment.center,
                    children: [
                      ClipOval(
                        child: SizedBox(
                          width: 30,
                          height: 30,
                          child: isGolden
                              ? AnimatedBuilder(
                                  animation: _goldController,
                                  builder: (context, _) {
                                    return CustomPaint(
                                      painter: EmblemPresetPainter(
                                        preset: preset,
                                        isGolden: true,
                                        animationProgress:
                                            _goldController.value,
                                      ),
                                    );
                                  },
                                )
                              : CustomPaint(
                                  painter: EmblemPresetPainter(
                                    preset: preset,
                                  ),
                                ),
                        ),
                      ),
                      if (isLocked)
                        Positioned(
                          right: -3,
                          bottom: -2,
                          child: Container(
                            width: 13,
                            height: 13,
                            decoration: BoxDecoration(
                              color: cs.surface,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: const Color(0xFFF59E0B),
                                width: 0.9,
                              ),
                            ),
                            child: const Icon(
                              Symbols.lock,
                              size: 8.5,
                              color: Color(0xFFD97706),
                            ),
                          ),
                        ),
                      if (isUploadingThis)
                        const SizedBox(
                          width: 30,
                          height: 30,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    preset.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w600,
                      color: isLocked
                          ? cs.onSurface.withValues(alpha: 0.72)
                          : null,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
