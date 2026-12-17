import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/services/media_cache_manager.dart';
import 'package:anitrack/core/utils/platform_guard.dart';
import 'package:anitrack/shared/widgets/loading_shimmer.dart';

/// Shared resilient network image wrapper with aspect-preserving single-axis memory caching,
/// consistent shimmer/container placeholders, error fallbacks, and tap-to-retry support.
class AniNetworkImage extends StatefulWidget {
  final String imageUrl;
  final double? width;
  final double? height;
  final BoxFit fit;
  final Alignment alignment;
  final int? memCacheWidth;
  final Duration fadeInDuration;
  final bool useShimmerPlaceholder;
  final bool showRetryOnError;
  final bool showRetryLabel;
  final IconData errorIcon;
  final double errorIconSize;
  final Widget? placeholder;
  final Widget? errorWidget;
  final String? semanticLabel;
  final bool excludeFromSemantics;

  const AniNetworkImage({
    super.key,
    required this.imageUrl,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.alignment = Alignment.center,
    this.memCacheWidth,
    this.fadeInDuration = const Duration(milliseconds: 220),
    this.useShimmerPlaceholder = false,
    this.showRetryOnError = true,
    this.showRetryLabel = false,
    this.errorIcon = Symbols.broken_image,
    this.errorIconSize = 24,
    this.placeholder,
    this.errorWidget,
    this.semanticLabel,
    this.excludeFromSemantics = false,
  });

  @override
  State<AniNetworkImage> createState() => _AniNetworkImageState();
}

class _AniNetworkImageState extends State<AniNetworkImage> {
  int _retryAttempt = 0;

  void _retry() {
    if (!mounted) return;
    setState(() => _retryAttempt++);
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final dpr = (MediaQuery.maybeDevicePixelRatioOf(context) ?? 2.0).clamp(1.0, 2.0);
    final viewportWidth = MediaQuery.maybeSizeOf(context)?.width;
    final cleanPath = (Uri.tryParse(widget.imageUrl)?.path ?? widget.imageUrl)
        .split('?')
        .first
        .toLowerCase();
    final isAnimatedGif = cleanPath.endsWith('.gif');
    final resolvedMemCacheWidth = (PlatformGuard.isWeb || isAnimatedGif)
        ? null
        : (widget.memCacheWidth ??
            ((widget.width != null && widget.width!.isFinite && widget.width! > 0)
                ? (widget.width! * dpr).round().clamp(48, 1440)
                : (viewportWidth != null &&
                        viewportWidth.isFinite &&
                        viewportWidth > 0)
                    ? (viewportWidth * dpr)
                        .round()
                        .clamp(320, PlatformGuard.isMobileTouch ? 1280 : 1440)
                    : null));

    final imageWidget = CachedNetworkImage(
      key: ValueKey('${widget.imageUrl}#$_retryAttempt'),
      imageUrl: widget.imageUrl,
      cacheManager: AniMediaCacheManager.instance.cacheManager,
      width: widget.width,
      height: widget.height,
      fit: widget.fit,
      alignment: widget.alignment,
      memCacheWidth: resolvedMemCacheWidth,
      fadeInDuration: PlatformGuard.networkImageFadeDuration(widget.fadeInDuration),
      placeholder: (context, _) {
        if (widget.placeholder != null) return widget.placeholder!;
        if (widget.useShimmerPlaceholder) {
          return ShimmerBox(
            width: widget.width ?? double.infinity,
            height: widget.height ?? double.infinity,
          );
        }
        return Container(
          width: widget.width,
          height: widget.height,
          color: colorScheme.surfaceContainerHighest,
        );
      },
      errorWidget: (context, _, _) {
        if (widget.errorWidget != null) return widget.errorWidget!;
        final fallback = Container(
          width: widget.width,
          height: widget.height,
          color: colorScheme.surfaceContainerHighest,
          alignment: Alignment.center,
          padding: const EdgeInsets.all(8),
          child: widget.showRetryLabel
              ? Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      widget.errorIcon,
                      size: widget.errorIconSize,
                      color: colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Image failed to load',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                          ),
                    ),
                    if (widget.showRetryOnError) ...[
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        onPressed: _retry,
                        icon: const Icon(Symbols.refresh, size: 16),
                        label: const Text('Retry'),
                      ),
                    ],
                  ],
                )
              : Icon(
                  widget.showRetryOnError ? Symbols.refresh : widget.errorIcon,
                  size: widget.errorIconSize,
                  color: colorScheme.onSurfaceVariant,
                ),
        );

        if (!widget.showRetryOnError || widget.showRetryLabel) {
          return fallback;
        }
        return Semantics(
          button: true,
          label: 'Retry loading image',
          child: Tooltip(
            message: 'Tap to retry image',
            child: InkWell(
              onTap: _retry,
              child: fallback,
            ),
          ),
        );
      },
    );

    if (widget.excludeFromSemantics) {
      return ExcludeSemantics(child: imageWidget);
    }
    if (widget.semanticLabel != null && widget.semanticLabel!.isNotEmpty) {
      return Semantics(
        image: true,
        label: widget.semanticLabel,
        excludeSemantics: true,
        child: imageWidget,
      );
    }
    return imageWidget;
  }
}
