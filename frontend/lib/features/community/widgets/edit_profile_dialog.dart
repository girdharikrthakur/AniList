import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/constants/app_spacing.dart';
import 'package:anitrack/core/providers/feature_flags_provider.dart';
import 'package:anitrack/core/theme/app_transitions.dart';
import 'package:anitrack/features/auth/providers/auth_state_provider.dart';
import 'package:anitrack/features/community/models/user_profile_models.dart';
import 'package:anitrack/features/community/providers/user_profile_provider.dart';
import 'package:anitrack/features/community/widgets/profile_header_banner.dart';
import 'package:anitrack/features/profile/widgets/avatar_picker_dialog.dart';
import 'package:anitrack/shared/design_system/design_system.dart';
import 'package:anitrack/shared/widgets/ani_network_image.dart';

const List<({String id, String label, Color color})> _kProfileAccentOptions = [
  (id: 'indigo', label: 'Indigo', color: Color(0xFF6366F1)),
  (id: 'cyan', label: 'Cyan', color: Color(0xFF06B6D4)),
  (id: 'amber', label: 'Amber', color: Color(0xFFF59E0B)),
  (id: 'rose', label: 'Rose', color: Color(0xFFF43F5E)),
  (id: 'emerald', label: 'Emerald', color: Color(0xFF10B981)),
];

Future<void> showEditProfileDialog(
  BuildContext context, {
  required String identifier,
  required FullUserProfileModel initialProfile,
}) {
  return showAniDialog<void>(
    context: context,
    builder: (_) => _EditProfileDialog(
      identifier: identifier,
      initialProfile: initialProfile,
    ),
  );
}

class _EditProfileDialog extends ConsumerStatefulWidget {
  final String identifier;
  final FullUserProfileModel initialProfile;

  const _EditProfileDialog({
    required this.identifier,
    required this.initialProfile,
  });

  @override
  ConsumerState<_EditProfileDialog> createState() => _EditProfileDialogState();
}

class _EditProfileDialogState extends ConsumerState<_EditProfileDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _displayNameCtrl;
  late final TextEditingController _bioCtrl;
  late final TextEditingController _locationCtrl;
  late final TextEditingController _websiteCtrl;

  late String _accent;
  late bool _showLikesPublicly;
  late bool _showWatchlistPublicly;
  String? _bannerUrl;
  String? _avatarUrl;

  bool _isSaving = false;
  bool _isUploadingBanner = false;
  String? _errorBanner;

  @override
  void initState() {
    super.initState();
    final p = widget.initialProfile;
    _displayNameCtrl = TextEditingController(text: p.displayName ?? '');
    _bioCtrl = TextEditingController(text: p.bio ?? '');
    _locationCtrl = TextEditingController(text: p.location ?? '');
    _websiteCtrl = TextEditingController(text: p.websiteUrl ?? '');
    _accent = p.profileAccent;
    _showLikesPublicly = p.showLikesPublicly;
    _showWatchlistPublicly = p.showWatchlistPublicly;
    _bannerUrl = p.bannerUrl;
    _avatarUrl = p.avatarUrl;
  }

  @override
  void dispose() {
    _displayNameCtrl.dispose();
    _bioCtrl.dispose();
    _locationCtrl.dispose();
    _websiteCtrl.dispose();
    super.dispose();
  }

  bool get _hasUnsavedTextChanges {
    final p = widget.initialProfile;
    return _displayNameCtrl.text.trim() != (p.displayName ?? '').trim() ||
        _bioCtrl.text.trim() != (p.bio ?? '').trim() ||
        _locationCtrl.text.trim() != (p.location ?? '').trim() ||
        _websiteCtrl.text.trim() != (p.websiteUrl ?? '').trim() ||
        _accent != p.profileAccent ||
        _showLikesPublicly != p.showLikesPublicly ||
        _showWatchlistPublicly != p.showWatchlistPublicly;
  }

  Future<void> _pickAndUploadBanner() async {
    if (_isUploadingBanner) return;
    setState(() {
      _errorBanner = null;
      _isUploadingBanner = true;
    });
    try {
      final res = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['png', 'jpg', 'jpeg', 'webp', 'gif'],
        withData: true,
        allowMultiple: false,
      );
      if (res == null || res.files.isEmpty) {
        if (mounted) setState(() => _isUploadingBanner = false);
        return;
      }
      final file = res.files.first;
      Uint8List? bytes = file.bytes;
      if (bytes == null || bytes.isEmpty) {
        try {
          bytes = await file.xFile.readAsBytes();
        } catch (_) {}
      }
      if (bytes == null || bytes.isEmpty) {
        if (mounted) {
          setState(() {
            _isUploadingBanner = false;
            _errorBanner = 'Could not read selected banner image file.';
          });
        }
        return;
      }
      if (bytes.length > 8 * 1024 * 1024) {
        if (mounted) {
          setState(() {
            _isUploadingBanner = false;
            _errorBanner = 'Banner image must be 8 MB or smaller.';
          });
        }
        return;
      }

      final notifier =
          ref.read(userProfileControllerProvider(widget.identifier).notifier);
      final updated = await notifier.uploadBanner(bytes, file.name);
      if (!mounted) return;
      if (updated != null) {
        setState(() {
          _isUploadingBanner = false;
          _bannerUrl = updated.bannerUrl;
        });
        InAppNotification.success(context, 'Cover banner updated.');
      } else {
        setState(() {
          _isUploadingBanner = false;
          _errorBanner =
              notifier.lastErrorMessage ?? 'Unable to upload banner image.';
        });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isUploadingBanner = false;
        _errorBanner = 'Unable to pick banner image.';
      });
    }
  }

  Future<void> _removeBanner() async {
    if (_isUploadingBanner) return;
    setState(() {
      _errorBanner = null;
      _isUploadingBanner = true;
    });
    final notifier =
        ref.read(userProfileControllerProvider(widget.identifier).notifier);
    final updated = await notifier.removeBanner();
    if (!mounted) return;
    if (updated != null) {
      setState(() {
        _isUploadingBanner = false;
        _bannerUrl = null;
      });
      InAppNotification.info(context, 'Cover banner removed.');
    } else {
      setState(() {
        _isUploadingBanner = false;
        _errorBanner = notifier.lastErrorMessage ?? 'Unable to remove banner.';
      });
    }
  }

  Future<void> _openAvatarEditor() async {
    await AvatarPickerDialog.show(context);
    if (!mounted) return;
    final currentUser = ref.read(currentUserProvider);
    final notifier =
        ref.read(userProfileControllerProvider(widget.identifier).notifier);
    await notifier.load(silent: true);
    if (!mounted) return;
    setState(() {
      _avatarUrl = currentUser?.avatarUrl ?? _avatarUrl;
    });
  }

  Future<void> _saveProfile() async {
    if (_isSaving || _isUploadingBanner) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() {
      _isSaving = true;
      _errorBanner = null;
    });

    final notifier =
        ref.read(userProfileControllerProvider(widget.identifier).notifier);
    final updated = await notifier.updateProfile({
      'display_name': _displayNameCtrl.text.trim(),
      'bio': _bioCtrl.text.trim(),
      'location': _locationCtrl.text.trim(),
      'website_url': _websiteCtrl.text.trim(),
      'profile_accent': _accent,
      'show_likes_publicly': _showLikesPublicly,
      'show_watchlist_publicly': _showWatchlistPublicly,
    });

    if (!mounted) return;
    if (updated != null) {
      InAppNotification.success(context, 'Profile updated.');
      Navigator.of(context).pop();
    } else {
      setState(() {
        _isSaving = false;
        _errorBanner = notifier.lastErrorMessage ?? 'Could not save profile.';
      });
    }
  }

  Future<bool> _confirmDiscardIfNeeded() async {
    if (!_hasUnsavedTextChanges) return true;
    final discard = await showAniDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Discard changes?'),
        content: const Text(
          'You have unsaved profile edits. Closing now will discard them.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Keep editing'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Discard'),
          ),
        ],
      ),
    );
    return discard ?? false;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final flags = ref.watch(featureFlagsProvider);
    final accentColor = resolveProfileAccentColor(_accent, cs);

    return PopScope(
      canPop: !_hasUnsavedTextChanges && !_isSaving,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final discard = await _confirmDiscardIfNeeded();
        if (discard && context.mounted) {
          Navigator.of(context).pop();
        }
      },
      child: Dialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
        shape: RoundedRectangleBorder(
          borderRadius: AniSurfaceStyle.panelBorderRadiusOf(context),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560, maxHeight: 760),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Modal Header
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                child: Row(
                  children: [
                    IconButton(
                      tooltip: 'Close',
                      icon: const Icon(Symbols.close),
                      onPressed: () async {
                        if (!_hasUnsavedTextChanges ||
                            await _confirmDiscardIfNeeded()) {
                          if (context.mounted) Navigator.of(context).pop();
                        }
                      },
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        'Edit profile',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    AniButton.primary(
                      key: const Key('edit_profile_save_btn'),
                      size: AniButtonSize.small,
                      isLoading: _isSaving,
                      label: 'Save',
                      onPressed: (_isSaving || _isUploadingBanner)
                          ? null
                          : _saveProfile,
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),

              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.only(bottom: AppSpacing.lg),
                  child: Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Interactive Banner & Avatar Header Preview
                        Stack(
                          clipBehavior: Clip.none,
                          children: [
                            Padding(
                              padding: const EdgeInsets.only(bottom: 42),
                              child: AspectRatio(
                                aspectRatio: 3 / 1,
                                child: Stack(
                                  fit: StackFit.expand,
                                  children: [
                                    if (_bannerUrl != null &&
                                        _bannerUrl!.isNotEmpty)
                                      AniNetworkImage(
                                        imageUrl: _bannerUrl!,
                                        fit: BoxFit.cover,
                                      )
                                    else
                                      Container(
                                        decoration: BoxDecoration(
                                          gradient: LinearGradient(
                                            colors: [
                                              accentColor.withValues(alpha: 0.42),
                                              cs.surfaceContainerHighest,
                                            ],
                                          ),
                                        ),
                                      ),
                                    Container(
                                      color: Colors.black.withValues(alpha: 0.28),
                                    ),
                                    Center(
                                      child: _isUploadingBanner
                                          ? const CircularProgressIndicator(
                                              color: Colors.white,
                                            )
                                          : flags.isCommunityProfileBannersEnabled
                                              ? Wrap(
                                                  spacing: 12,
                                                  children: [
                                                    IconButton.filled(
                                                      key: const Key('edit_banner_upload_btn'),
                                                      tooltip: 'Upload banner (3:1, max 8 MB)',
                                                      style: IconButton.styleFrom(
                                                        backgroundColor: Colors.black
                                                            .withValues(alpha: 0.62),
                                                        foregroundColor: Colors.white,
                                                      ),
                                                      icon: const Icon(Symbols.add_a_photo),
                                                      onPressed: _pickAndUploadBanner,
                                                    ),
                                                    if (_bannerUrl != null &&
                                                        _bannerUrl!.isNotEmpty)
                                                      IconButton.filled(
                                                        key: const Key('edit_banner_remove_btn'),
                                                        tooltip: 'Remove banner',
                                                        style: IconButton.styleFrom(
                                                          backgroundColor: Colors.black
                                                              .withValues(alpha: 0.62),
                                                          foregroundColor: Colors.white,
                                                        ),
                                                        icon: const Icon(Symbols.delete_outline),
                                                        onPressed: _removeBanner,
                                                      ),
                                                  ],
                                                )
                                              : const SizedBox.shrink(),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            Positioned(
                              left: AppSpacing.md,
                              bottom: 0,
                              child: GestureDetector(
                                onTap: _openAvatarEditor,
                                child: Stack(
                                  alignment: Alignment.center,
                                  children: [
                                    Container(
                                      width: 82,
                                      height: 82,
                                      padding: const EdgeInsets.all(3),
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: cs.surface,
                                      ),
                                      child: ClipOval(
                                        child: _avatarUrl != null &&
                                                _avatarUrl!.isNotEmpty
                                            ? AniNetworkImage(
                                                imageUrl: _avatarUrl!,
                                                width: 76,
                                                height: 76,
                                                fit: BoxFit.cover,
                                              )
                                            : Container(
                                                color: accentColor.withValues(alpha: 0.2),
                                                alignment: Alignment.center,
                                                child: Text(
                                                  widget.initialProfile.username[0]
                                                      .toUpperCase(),
                                                  style: TextStyle(
                                                    fontSize: 28,
                                                    fontWeight: FontWeight.w800,
                                                    color: accentColor,
                                                  ),
                                                ),
                                              ),
                                      ),
                                    ),
                                    Container(
                                      width: 32,
                                      height: 32,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: Colors.black.withValues(alpha: 0.56),
                                      ),
                                      child: const Icon(
                                        Symbols.photo_camera,
                                        size: 16,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),

                        if (_errorBanner != null) ...[
                          const SizedBox(height: AppSpacing.sm),
                          Container(
                            margin: const EdgeInsets.symmetric(
                              horizontal: AppSpacing.md,
                            ),
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: cs.errorContainer.withValues(alpha: 0.65),
                              borderRadius:
                                  AniSurfaceStyle.chipBorderRadiusOf(context),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  Symbols.error_outline,
                                  size: 18,
                                  color: cs.onErrorContainer,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    _errorBanner!,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: cs.onErrorContainer,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],

                        Padding(
                          padding: const EdgeInsets.fromLTRB(
                            AppSpacing.md,
                            AppSpacing.md,
                            AppSpacing.md,
                            0,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              TextFormField(
                                key: const Key('edit_profile_display_name'),
                                controller: _displayNameCtrl,
                                maxLength: 50,
                                decoration: const InputDecoration(
                                  labelText: 'Display Name',
                                  hintText: 'How others see your name',
                                  border: OutlineInputBorder(),
                                ),
                                validator: (v) {
                                  if (v != null && v.trim().length > 50) {
                                    return 'Maximum 50 characters.';
                                  }
                                  return null;
                                },
                              ),
                              const SizedBox(height: AppSpacing.sm),
                              TextFormField(
                                key: const Key('edit_profile_bio'),
                                controller: _bioCtrl,
                                maxLength: 280,
                                minLines: 3,
                                maxLines: 5,
                                decoration: const InputDecoration(
                                  labelText: 'Bio',
                                  hintText: 'Share favorite genres, @handles, or #tags',
                                  alignLabelWithHint: true,
                                  border: OutlineInputBorder(),
                                ),
                              ),
                              const SizedBox(height: AppSpacing.sm),
                              TextFormField(
                                key: const Key('edit_profile_location'),
                                controller: _locationCtrl,
                                maxLength: 60,
                                decoration: const InputDecoration(
                                  labelText: 'Location',
                                  hintText: 'Tokyo, Kyoto, or anywhere',
                                  prefixIcon: Icon(Symbols.location_on),
                                  border: OutlineInputBorder(),
                                ),
                              ),
                              const SizedBox(height: AppSpacing.sm),
                              TextFormField(
                                key: const Key('edit_profile_website'),
                                controller: _websiteCtrl,
                                maxLength: 300,
                                keyboardType: TextInputType.url,
                                decoration: const InputDecoration(
                                  labelText: 'Website',
                                  hintText: 'https://example.com',
                                  prefixIcon: Icon(Symbols.link),
                                  border: OutlineInputBorder(),
                                ),
                                validator: (val) {
                                  final clean = (val ?? '').trim();
                                  if (clean.isEmpty) return null;
                                  final uri = Uri.tryParse(clean);
                                  if (uri == null ||
                                      (uri.scheme.toLowerCase() != 'http' &&
                                          uri.scheme.toLowerCase() != 'https') ||
                                      uri.host.isEmpty ||
                                      !uri.host.contains('.') ||
                                      uri.userInfo.isNotEmpty) {
                                    return 'Enter a valid http:// or https:// website URL.';
                                  }
                                  return null;
                                },
                              ),
                              const SizedBox(height: AppSpacing.md),
                              Text(
                                'Profile Accent Theme',
                                style: theme.textTheme.labelLarge?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: _kProfileAccentOptions.map((opt) {
                                  final selected = _accent == opt.id;
                                  return ChoiceChip(
                                    selected: selected,
                                    onSelected: (_) =>
                                        setState(() => _accent = opt.id),
                                    avatar: CircleAvatar(
                                      backgroundColor: opt.color,
                                      radius: 8,
                                    ),
                                    label: Text(opt.label),
                                  );
                                }).toList(),
                              ),
                              const SizedBox(height: AppSpacing.md),
                              const Divider(height: 1),
                              SwitchListTile(
                                contentPadding: EdgeInsets.zero,
                                title: const Text('Show liked posts publicly'),
                                subtitle: const Text(
                                  'Allow visitors to browse your Likes tab',
                                ),
                                value: _showLikesPublicly,
                                onChanged: (val) =>
                                    setState(() => _showLikesPublicly = val),
                              ),
                              SwitchListTile(
                                contentPadding: EdgeInsets.zero,
                                title: const Text('Show anime list publicly'),
                                subtitle: const Text(
                                  'Share watchlist highlights in your Anime & Lists tab',
                                ),
                                value: _showWatchlistPublicly,
                                onChanged: (val) => setState(
                                    () => _showWatchlistPublicly = val),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
