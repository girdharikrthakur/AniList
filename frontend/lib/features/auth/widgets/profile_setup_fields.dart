import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/constants/regions.dart';
import 'package:anitrack/features/auth/providers/auth_state_provider.dart';
import 'package:anitrack/features/profile/widgets/avatar_emblems.dart';
import 'package:anitrack/shared/design_system/design_system.dart';
import 'package:anitrack/shared/widgets/ani_network_image.dart';

/// Reusable circular avatar widget displaying user profile image, animated
/// supporter golden emblem, or crisp monogram fallback.
class UserAvatarBadge extends StatelessWidget {
  final String? avatarUrl;
  final String username;
  final double size;
  final bool isGuest;
  final Color? borderColor;

  const UserAvatarBadge({
    super.key,
    required this.avatarUrl,
    required this.username,
    this.size = 32,
    this.isGuest = false,
    this.borderColor,
  });

  String get _initial {
    final clean = username.trim();
    if (clean.isEmpty) return '?';
    return clean.substring(0, 1).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final cleanUrl = avatarUrl?.trim();
    final hasUrl = cleanUrl != null && cleanUrl.isNotEmpty;
    final goldenPreset = resolveGoldenEmblemFromUrl(cleanUrl);

    if (goldenPreset != null) {
      return _AnimatedGoldenEmblemAvatar(
        preset: goldenPreset,
        size: size,
        borderColor: borderColor ?? const Color(0xFFF59E0B),
      );
    }

    final fallback = Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: isGuest
            ? cs.surfaceContainerHighest
            : cs.primary.withValues(alpha: 0.16),
      ),
      child: isGuest
          ? Icon(
              Symbols.person,
              size: size * 0.54,
              color: cs.onSurfaceVariant,
            )
          : Text(
              _initial,
              style: TextStyle(
                fontSize: (size * 0.42).clamp(11.0, 28.0),
                fontWeight: FontWeight.w800,
                color: cs.primary,
                height: 1.0,
              ),
            ),
    );

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: borderColor ?? cs.outlineVariant.withValues(alpha: 0.45),
          width: 1.2,
        ),
      ),
      child: ClipOval(
        child: hasUrl
            ? AniNetworkImage(
                imageUrl: cleanUrl,
                width: size,
                height: size,
                memCacheWidth: (size * 2.5).round().clamp(64, 360),
                fit: BoxFit.cover,
                showRetryOnError: false,
                placeholder: fallback,
                errorWidget: fallback,
              )
            : fallback,
      ),
    );
  }
}

class _AnimatedGoldenEmblemAvatar extends StatefulWidget {
  final AvatarEmblemPreset preset;
  final double size;
  final Color borderColor;

  const _AnimatedGoldenEmblemAvatar({
    required this.preset,
    required this.size,
    required this.borderColor,
  });

  @override
  State<_AnimatedGoldenEmblemAvatar> createState() =>
      _AnimatedGoldenEmblemAvatarState();
}

class _AnimatedGoldenEmblemAvatarState extends State<_AnimatedGoldenEmblemAvatar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2800),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      if (_controller.isAnimating) _controller.stop();
      _controller.value = 0.35;
    } else if (!_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: widget.size,
      height: widget.size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: widget.borderColor,
          width: 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFFF59E0B).withValues(alpha: 0.28),
            blurRadius: 6,
          ),
        ],
      ),
      child: ClipOval(
        child: RepaintBoundary(
          child: AnimatedBuilder(
            animation: _controller,
            builder: (context, _) {
              return CustomPaint(
                size: Size.square(widget.size),
                painter: EmblemPresetPainter(
                  preset: widget.preset,
                  isGolden: true,
                  animationProgress: _controller.value,
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

const List<String> kProfileAvatarAllowedExtensions = ['png', 'jpg', 'jpeg', 'webp'];
const int kProfileAvatarMaxBytes = 2 * 1024 * 1024;
const int kProfileAvatarMinDim = 128;
const int kProfileAvatarMaxDim = 2048;
const String kProfileAvatarRulesLabel =
    'PNG, JPG, WebP • 128x128 to 2048x2048 px • Max 2 MB';

/// Decodes raw image bytes to verify resolution constraints before uploading.
Future<({bool ok, String? error})> validateProfileAvatarBytes({
  required Uint8List bytes,
  required String filename,
}) async {
  final lowerName = filename.trim().toLowerCase();
  final ext = lowerName.contains('.') ? lowerName.split('.').last : '';
  if (!kProfileAvatarAllowedExtensions.contains(ext)) {
    return (
      ok: false,
      error: 'Unsupported format. Please choose PNG, JPG, JPEG, or WebP.',
    );
  }
  if (bytes.lengthInBytes > kProfileAvatarMaxBytes) {
    return (
      ok: false,
      error: 'Profile image exceeds the 2 MB size limit.',
    );
  }
  ui.Codec? codec;
  ui.FrameInfo? frame;
  try {
    codec = await ui.instantiateImageCodec(bytes);
    frame = await codec.getNextFrame();
    final width = frame.image.width;
    final height = frame.image.height;
    if (width < kProfileAvatarMinDim || height < kProfileAvatarMinDim) {
      return (
        ok: false,
        error:
            'Image resolution ${width}x$height px is too small. Minimum required is ${kProfileAvatarMinDim}x$kProfileAvatarMinDim px.',
      );
    }
    if (width > kProfileAvatarMaxDim || height > kProfileAvatarMaxDim) {
      return (
        ok: false,
        error:
            'Image resolution ${width}x$height px exceeds the ${kProfileAvatarMaxDim}x$kProfileAvatarMaxDim px limit.',
      );
    }
    return (ok: true, error: null);
  } catch (_) {
    return (
      ok: false,
      error: 'Could not decode the selected image file. Please try another PNG, JPG, or WebP image.',
    );
  } finally {
    frame?.image.dispose();
    codec?.dispose();
  }
}

/// Opens a cross-platform image file picker, validates format, size (<= 2 MB),
/// and resolution (128x128 to 2048x2048 px), then uploads to `/auth/me/avatar`.
Future<({bool ok, String? avatarUrl, String? error})> pickAndUploadProfileAvatar(
  BuildContext context,
  WidgetRef ref,
) async {
  try {
    final result = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: kProfileAvatarAllowedExtensions,
      withData: true,
      allowMultiple: false,
    );
    if (result == null || result.files.isEmpty) {
      return (ok: false, avatarUrl: null, error: null);
    }

    final file = result.files.first;
    Uint8List? bytes = file.bytes;
    if (bytes == null || bytes.isEmpty) {
      try {
        bytes = await file.xFile.readAsBytes();
      } catch (_) {}
    }

    if (bytes == null || bytes.isEmpty) {
      return (
        ok: false,
        avatarUrl: null,
        error: 'Could not read the selected image file.',
      );
    }

    final resolvedName = file.name.isNotEmpty ? file.name : 'avatar.png';
    final localCheck = await validateProfileAvatarBytes(
      bytes: bytes,
      filename: resolvedName,
    );
    if (!localCheck.ok) {
      return (
        ok: false,
        avatarUrl: null,
        error: localCheck.error,
      );
    }

    final uploadRes = await ref.read(authStateProvider.notifier).uploadAvatar(
          bytes: bytes,
          filename: resolvedName,
        );
    if (!uploadRes.ok) {
      return (
        ok: false,
        avatarUrl: null,
        error: uploadRes.error ?? 'Avatar upload failed.',
      );
    }
    return (
      ok: true,
      avatarUrl: uploadRes.user?.avatarUrl,
      error: null,
    );
  } catch (e) {
    return (
      ok: false,
      avatarUrl: null,
      error: 'Unable to open image picker.',
    );
  }
}

/// Searchable ISO-3166 alpha-2 region selector shared by Onboarding and Account Settings.
class RegionDropdownField extends StatelessWidget {
  final String? value;
  final ValueChanged<String> onChanged;
  final String? errorText;
  final String label;
  final bool enabled;

  const RegionDropdownField({
    super.key,
    required this.value,
    required this.onChanged,
    this.errorText,
    this.label = 'Region / Country',
    this.enabled = true,
  });

  @override
  Widget build(BuildContext context) {
    final normalized = AniRegions.normalizeCode(value);
    return AniDropdown<String>(
      value: normalized,
      label: label,
      hint: 'Select your country or region',
      errorText: errorText,
      prefixIcon: Symbols.public,
      searchable: true,
      enabled: enabled,
      menuHeader: 'Select Region',
      menuMaxHeight: 320,
      items: AniRegions.supported
          .map(
            (r) => AniDropdownItem<String>(
              value: r.code,
              label: r.name,
              sublabel: r.code,
              icon: Symbols.location_on,
            ),
          )
          .toList(),
      triggerLabelBuilder: (selected) =>
          selected != null ? '${selected.label} (${selected.value})' : 'Select your region',
      onChanged: onChanged,
    );
  }
}
