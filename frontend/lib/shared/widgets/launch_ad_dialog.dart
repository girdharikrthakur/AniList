import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:anitrack/core/constants/app_constants.dart';
import 'package:anitrack/core/constants/app_spacing.dart';
import 'package:anitrack/core/providers/feature_flags_provider.dart';
import 'package:anitrack/shared/design_system/ani_button.dart';
import 'package:anitrack/shared/design_system/ani_dialog.dart';

class LaunchAdDialog extends StatelessWidget {
  final Map<String, dynamic>? payload;

  const LaunchAdDialog({super.key, this.payload});

  static Future<void> checkAndShow(BuildContext context, WidgetRef ref) async {
    try {
      final flags = ref.read(featureFlagsProvider);
      // Strictly gated by feature flag (default false)
      if (!flags.isLaunchAdEnabled) return;

      if (Hive.isBoxOpen(AppConstants.settingsBoxName)) {
        final box = Hive.box(AppConstants.settingsBoxName);
        final lastShown = box.get('last_launch_ad_timestamp', defaultValue: 0) as int;
        final now = DateTime.now().millisecondsSinceEpoch;

        // Frequency capping: at most once every 12 hours
        if (now - lastShown < const Duration(hours: 12).inMilliseconds) return;

        // Record display timestamp
        await box.put('last_launch_ad_timestamp', now);
      }

      if (!context.mounted) return;
      await show(context, payload: flags.launchAdPayload);
    } catch (_) {}
  }

  static Future<void> show(BuildContext context, {Map<String, dynamic>? payload}) {
    return AniDialog.show<void>(
      context: context,
      maxWidth: 420,
      title: '', // Custom title inside card
      barrierDismissible: true,
      child: LaunchAdDialog(payload: payload),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final title = payload?['title'] as String? ?? 'AniTrack Supporter Pro';
    final subtitle = payload?['subtitle'] as String? ??
        'Support independent anime tracking & get exclusive badges, custom themes, and cloud backups.';
    final imageUrl = payload?['image_url'] as String? ??
        'https://images.unsplash.com/photo-1578632767115-351597cf2477?w=800&auto=format&fit=crop&q=80';
    final actionLabel = payload?['action_label'] as String? ?? 'Learn More';
    final actionUrl = payload?['action_url'] as String? ?? 'https://github.com';
    final badgeLabel = payload?['badge_label'] as String? ?? 'Sponsored';

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Image Banner with Overlay Badge & Close
        Stack(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(AppRadius.md),
              child: AspectRatio(
                aspectRatio: 16 / 9,
                child: CachedNetworkImage(
                  imageUrl: imageUrl,
                  fit: BoxFit.cover,
                  placeholder: (_, _) => Container(
                    color: colorScheme.surfaceContainerHighest,
                    child: Center(
                      child: Icon(Symbols.image, color: colorScheme.onSurfaceVariant),
                    ),
                  ),
                  errorWidget: (_, _, _) => Container(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          colorScheme.primaryContainer,
                          colorScheme.secondaryContainer,
                        ],
                      ),
                    ),
                    child: Center(
                      child: Icon(Symbols.campaign, size: 48, color: colorScheme.primary),
                    ),
                  ),
                ),
              ),
            ),
            // "Sponsored" Transparency Badge
            Positioned(
              top: 8,
              left: 8,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.75),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Symbols.verified, size: 12, color: colorScheme.primary),
                    const SizedBox(width: 4),
                    Text(
                      badgeLabel.toUpperCase(),
                      style: const TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 0.5,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),

        const SizedBox(height: AppSpacing.md),

        // Title
        Text(
          title,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.bold,
          ),
          textAlign: TextAlign.start,
        ),

        const SizedBox(height: AppSpacing.xs),

        // Subtitle / Description
        Text(
          subtitle,
          style: theme.textTheme.bodySmall?.copyWith(
            color: colorScheme.onSurfaceVariant,
            height: 1.4,
          ),
          textAlign: TextAlign.start,
        ),

        const SizedBox(height: AppSpacing.lg),

        // Action Buttons Row
        Row(
          children: [
            Expanded(
              child: AniButton.outline(
                label: 'Dismiss',
                onPressed: () => Navigator.of(context).pop(),
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: AniButton.primary(
                label: actionLabel,
                icon: Symbols.open_in_new,
                onPressed: () async {
                  final uri = Uri.tryParse(actionUrl);
                  if (uri != null) {
                    try {
                      await launchUrl(uri, mode: LaunchMode.externalApplication);
                    } catch (_) {}
                  }
                  if (context.mounted) {
                    Navigator.of(context).pop();
                  }
                },
              ),
            ),
          ],
        ),
      ],
    );
  }
}
