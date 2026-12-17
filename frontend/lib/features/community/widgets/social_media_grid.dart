import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/theme/app_theme.dart';
import 'package:anitrack/features/community/models/community_models.dart';
import 'package:anitrack/shared/widgets/ani_network_image.dart';

/// X / Twitter-style responsive 1-to-4 image grid for social posts and live preview.
class SocialMediaGrid extends StatelessWidget {
  final List<String> imageUrls;
  final void Function(int index)? onRemove;
  final double? borderRadius;

  const SocialMediaGrid({
    super.key,
    required this.imageUrls,
    this.onRemove,
    this.borderRadius,
  });

  @override
  Widget build(BuildContext context) {
    final resolved = imageUrls
        .map((u) => resolveCommunityMediaUrl(u) ?? u.trim())
        .where((u) => u.isNotEmpty)
        .take(4)
        .toList();
    if (resolved.isEmpty) return const SizedBox.shrink();

    Widget buildTile(int index) {
      final url = resolved[index];
      return Stack(
        fit: StackFit.expand,
        children: [
          AniNetworkImage(
            imageUrl: url,
            memCacheWidth: resolved.length == 1 ? 960 : 540,
            fit: BoxFit.cover,
            showRetryOnError: false,
            placeholder: Container(
              color: Theme.of(context).colorScheme.surfaceContainerHighest,
            ),
            errorWidget: Container(
              color: Theme.of(context).colorScheme.surfaceContainerHighest,
              child: const Center(child: Icon(Symbols.broken_image, size: 22)),
            ),
          ),
          if (onRemove != null)
            Positioned(
              top: 6,
              right: 6,
              child: Tooltip(
                message: 'Remove image',
                child: Material(
                  color: Colors.black.withValues(alpha: 0.72),
                  shape: const CircleBorder(),
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: () => onRemove!(index),
                    child: const Padding(
                      padding: EdgeInsets.all(5),
                      child: Icon(Symbols.close, size: 14, color: Colors.white),
                    ),
                  ),
                ),
              ),
            ),
        ],
      );
    }

    Widget grid;
    if (resolved.length == 1) {
      grid = AspectRatio(
        aspectRatio: 16 / 9,
        child: buildTile(0),
      );
    } else if (resolved.length == 2) {
      grid = AspectRatio(
        aspectRatio: 16 / 9,
        child: Row(
          children: [
            Expanded(child: buildTile(0)),
            const SizedBox(width: 2),
            Expanded(child: buildTile(1)),
          ],
        ),
      );
    } else if (resolved.length == 3) {
      grid = AspectRatio(
        aspectRatio: 16 / 9,
        child: Row(
          children: [
            Expanded(child: buildTile(0)),
            const SizedBox(width: 2),
            Expanded(
              child: Column(
                children: [
                  Expanded(child: buildTile(1)),
                  const SizedBox(height: 2),
                  Expanded(child: buildTile(2)),
                ],
              ),
            ),
          ],
        ),
      );
    } else {
      grid = AspectRatio(
        aspectRatio: 16 / 9,
        child: Column(
          children: [
            Expanded(
              child: Row(
                children: [
                  Expanded(child: buildTile(0)),
                  const SizedBox(width: 2),
                  Expanded(child: buildTile(1)),
                ],
              ),
            ),
            const SizedBox(height: 2),
            Expanded(
              child: Row(
                children: [
                  Expanded(child: buildTile(2)),
                  const SizedBox(width: 2),
                  Expanded(child: buildTile(3)),
                ],
              ),
            ),
          ],
        ),
      );
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(
        borderRadius ?? AniSurfaceStyle.mediaRadiusOf(context),
      ),
      child: grid,
    );
  }
}
