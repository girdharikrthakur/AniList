import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/constants/app_spacing.dart';
import 'package:anitrack/core/utils/external_url_launcher.dart';
import 'package:anitrack/features/community/models/community_models.dart';
import 'package:anitrack/shared/design_system/design_system.dart';
import 'package:anitrack/shared/widgets/ani_network_image.dart';

/// Rich Open Graph link preview card rendered when external site URLs are shared in posts.
class OgLinkPreviewCard extends StatelessWidget {
  final OgLinkPreviewModel preview;
  final Color? accentColor;
  final VoidCallback? onRemove;
  final VoidCallback? onTapOverride;
  final bool compact;

  const OgLinkPreviewCard({
    super.key,
    required this.preview,
    this.accentColor,
    this.onRemove,
    this.onTapOverride,
    this.compact = false,
  });

  Future<void> _openUrl(BuildContext context) async {
    await safeLaunchExternalUrl(
      preview.url,
      context: context,
      failureMessage: 'Could not open external link safely.',
      uriValidator: (uri) =>
          (uri.scheme == 'http' || uri.scheme == 'https') && uri.host.isNotEmpty,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final accent = accentColor ?? cs.primary;
    final hasImage = preview.imageUrl != null && preview.imageUrl!.isNotEmpty;
    final hasFavicon = preview.faviconUrl != null && preview.faviconUrl!.isNotEmpty;

    return Container(
      key: ValueKey('og_link_preview_${preview.url}'),
      decoration: BoxDecoration(
        color: cs.surfaceContainerLow.withValues(alpha: 0.72),
        borderRadius: AniSurfaceStyle.panelBorderRadiusOf(context),
        border: Border.all(
          color: cs.outlineVariant.withValues(alpha: 0.32),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTapOverride ?? () => _openUrl(context),
        child: Stack(
          children: [
            Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (hasImage && !compact)
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 210),
                    child: AspectRatio(
                      aspectRatio: 1.91 / 1,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          AniNetworkImage(
                            imageUrl: preview.imageUrl!,
                            memCacheWidth: 960,
                            fit: BoxFit.cover,
                            showRetryOnError: false,
                            errorWidget: Container(
                              color: cs.surfaceContainerHighest,
                              alignment: Alignment.center,
                              child: Icon(Symbols.link, size: 28, color: cs.onSurfaceVariant),
                            ),
                          ),
                          Positioned(
                            left: 10,
                            bottom: 10,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.74),
                                borderRadius: AniSurfaceStyle.badgeBorderRadiusOf(context),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (hasFavicon) ...[
                                    ClipRRect(
                                      borderRadius: BorderRadius.circular(3),
                                      child: AniNetworkImage(
                                        imageUrl: preview.faviconUrl!,
                                        width: 13,
                                        height: 13,
                                        fit: BoxFit.cover,
                                        showRetryOnError: false,
                                        errorWidget: const Icon(
                                          Symbols.public,
                                          size: 12,
                                          color: Colors.white,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 5),
                                  ] else ...[
                                    const Icon(Symbols.public, size: 12, color: Colors.white),
                                    const SizedBox(width: 5),
                                  ],
                                  Text(
                                    preview.siteName?.isNotEmpty == true
                                        ? preview.siteName!
                                        : preview.domain,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (hasImage && compact) ...[
                        ClipRRect(
                          borderRadius: AniSurfaceStyle.mediaBorderRadiusOf(context, compact: true),
                          child: SizedBox(
                            width: 72,
                            height: 72,
                            child: AniNetworkImage(
                              imageUrl: preview.imageUrl!,
                              memCacheWidth: 240,
                              fit: BoxFit.cover,
                              showRetryOnError: false,
                            ),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.md),
                      ],
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (!hasImage || compact) ...[
                              Row(
                                children: [
                                  if (hasFavicon) ...[
                                    ClipRRect(
                                      borderRadius: BorderRadius.circular(3),
                                      child: AniNetworkImage(
                                        imageUrl: preview.faviconUrl!,
                                        width: 14,
                                        height: 14,
                                        fit: BoxFit.cover,
                                        showRetryOnError: false,
                                        errorWidget: Icon(
                                          Symbols.public,
                                          size: 13,
                                          color: accent,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                  ] else ...[
                                    Icon(Symbols.public, size: 13, color: accent),
                                    const SizedBox(width: 5),
                                  ],
                                  Expanded(
                                    child: Text(
                                      preview.domain,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: theme.textTheme.labelSmall?.copyWith(
                                        color: accent,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                            ],
                            Text(
                              preview.title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w800,
                                height: 1.25,
                              ),
                            ),
                            if (preview.description != null &&
                                preview.description!.trim().isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Text(
                                preview.description!,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: cs.onSurfaceVariant,
                                  height: 1.35,
                                ),
                              ),
                            ],
                            const SizedBox(height: 5),
                            Row(
                              children: [
                                Icon(Symbols.open_in_new, size: 12, color: cs.onSurfaceVariant),
                                const SizedBox(width: 4),
                                Expanded(
                                  child: Text(
                                    preview.domain.isNotEmpty ? preview.domain : preview.url,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      fontSize: 11,
                                      color: cs.onSurfaceVariant,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (onRemove != null)
              Positioned(
                top: 8,
                right: 8,
                child: Material(
                  color: Colors.black.withValues(alpha: 0.7),
                  shape: const CircleBorder(),
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: onRemove,
                    child: const Padding(
                      padding: EdgeInsets.all(6),
                      child: Icon(Symbols.close, size: 16, color: Colors.white),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Shared composer suggestion banner displayed when a previewable URL is detected in post text.
class DetectedLinkBanner extends StatelessWidget {
  final String url;
  final bool isLoading;
  final VoidCallback? onAttach;
  final VoidCallback? onDismiss;

  const DetectedLinkBanner({
    super.key,
    required this.url,
    this.isLoading = false,
    this.onAttach,
    this.onDismiss,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: AppSurfaces.panelDecoration(
        context,
        borderColor: cs.primary.withValues(alpha: 0.3),
      ),
      child: Row(
        children: [
          Icon(Symbols.link, size: 16, color: cs.primary),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              url,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w600),
            ),
          ),
          const SizedBox(width: 8),
          AniButton.tonal(
            size: AniButtonSize.small,
            isLoading: isLoading,
            label: isLoading ? 'Generating Preview...' : 'Attach Preview Card',
            onPressed: isLoading ? null : onAttach,
          ),
          IconButton(
            tooltip: 'Dismiss suggestion',
            visualDensity: VisualDensity.compact,
            icon: const Icon(Symbols.close, size: 15),
            onPressed: onDismiss,
          ),
        ],
      ),
    );
  }
}
