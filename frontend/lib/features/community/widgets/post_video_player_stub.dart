import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/features/community/models/community_models.dart';
import 'package:anitrack/shared/design_system/design_system.dart';
import 'package:anitrack/shared/widgets/ani_network_image.dart';

Widget buildPlatformPostVideoPlayer({
  required BuildContext context,
  required String videoUrl,
  String? posterUrl,
  String? caption,
  bool compactCardPreview = false,
}) {
  final resolved = resolveCommunityMediaUrl(videoUrl) ?? videoUrl;
  return _StubVideoSurface(
    videoUrl: resolved,
    posterUrl: posterUrl,
    caption: caption,
  );
}

class _StubVideoSurface extends StatelessWidget {
  final String videoUrl;
  final String? posterUrl;
  final String? caption;

  const _StubVideoSurface({
    required this.videoUrl,
    this.posterUrl,
    this.caption,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final resolvedPoster = resolveCommunityMediaUrl(posterUrl);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ClipRRect(
          borderRadius: AniSurfaceStyle.mediaBorderRadiusOf(context),
          child: AspectRatio(
            aspectRatio: 16 / 9,
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (resolvedPoster != null)
                  AniNetworkImage(
                    imageUrl: resolvedPoster,
                    fit: BoxFit.cover,
                    showRetryOnError: false,
                    errorWidget: Container(color: Colors.black87),
                  )
                else
                  Container(color: Colors.black87),
                Center(
                  child: Container(
                    width: 56,
                    height: 56,
                    decoration: BoxDecoration(
                      color: cs.primary.withValues(alpha: 0.92),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Symbols.play_arrow, size: 32, color: Colors.white, fill: 1),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (caption != null && caption!.trim().isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(
            caption!,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant),
          ),
        ],
      ],
    );
  }
}
