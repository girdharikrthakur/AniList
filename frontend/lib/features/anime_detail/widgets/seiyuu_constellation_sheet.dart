import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/router/routes.dart';
import 'package:anitrack/core/services/media_cache_manager.dart';
import 'package:anitrack/core/theme/app_transitions.dart';
import 'package:anitrack/features/anime_detail/providers/seiyuu_constellation_provider.dart';
import 'package:anitrack/shared/design_system/design_system.dart';
import 'package:anitrack/shared/widgets/ani_network_image.dart';
import 'package:anitrack/shared/widgets/error_state.dart';

class SeiyuuConstellationSheet extends ConsumerWidget {
  final int animeId;

  const SeiyuuConstellationSheet({
    super.key,
    required this.animeId,
  });

  static Future<void> show(BuildContext context, int animeId) {
    return showAniModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => SeiyuuConstellationSheet(animeId: animeId),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final constellationAsync = ref.watch(seiyuuConstellationProvider(animeId));

    return DraggableScrollableSheet(
      initialChildSize: 0.85,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      expand: false,
      builder: (context, scrollController) {
        return Container(
          decoration: BoxDecoration(
            color: colorScheme.surface,
            borderRadius: AniSurfaceStyle.sheetBorderRadiusOf(context),
          ),
          child: Column(
            children: [
              // Sheet handle
              Center(
                child: Container(
                  margin: const EdgeInsets.only(top: 12, bottom: 8),
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: colorScheme.onSurfaceVariant.withValues(alpha: 0.4),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),

              // Header
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFF8B5CF6), Color(0xFFEC4899)],
                        ),
                        borderRadius: AniSurfaceStyle.mediaBorderRadiusOf(
                          context,
                          compact: true,
                        ),
                      ),
                      child: const Icon(Symbols.hub, color: Colors.white, size: 20),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Seiyuu Universe Constellation',
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Text(
                            'Discover shared voice actors and iconic roles across anime',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Symbols.close),
                      tooltip: 'Close',
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),

              // Content list
              Expanded(
                child: constellationAsync.when(
                  data: (data) {
                    if (data.constellation.isEmpty) {
                      return Center(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 40),
                          child: Text(
                            'No voice actor constellation mappings found.',
                            style: TextStyle(color: colorScheme.onSurfaceVariant),
                          ),
                        ),
                      );
                    }

                    return ListView.builder(
                      controller: scrollController,
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                      itemCount: data.constellation.length,
                      itemBuilder: (context, index) {
                        final node = data.constellation[index];
                        return Container(
                          margin: const EdgeInsets.only(bottom: 20),
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: colorScheme.surfaceContainerLow,
                            borderRadius: AniSurfaceStyle.cardBorderRadiusOf(context),
                            border: Border.all(
                              color: colorScheme.outlineVariant.withValues(alpha: 0.4),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // Voice Actor Identity Row
                              Row(
                                children: [
                                  CircleAvatar(
                                    radius: 24,
                                    backgroundImage: node.voiceActorImage != null
                                        ? CachedNetworkImageProvider(
                                            node.voiceActorImage!,
                                            cacheManager: AniMediaCacheManager.instance.cacheManager,
                                          )
                                        : null,
                                    child: node.voiceActorImage == null
                                        ? const Icon(Symbols.person, size: 24)
                                        : null,
                                  ),
                                  const SizedBox(width: 14),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Text(
                                              node.voiceActorName,
                                              style: theme.textTheme.titleSmall?.copyWith(
                                                fontWeight: FontWeight.bold,
                                              ),
                                            ),
                                            if (node.voiceActorNative != null) ...[
                                              const SizedBox(width: 8),
                                              Text(
                                                node.voiceActorNative!,
                                                style: TextStyle(
                                                  color: colorScheme.onSurfaceVariant,
                                                  fontSize: 12,
                                                ),
                                              ),
                                            ],
                                          ],
                                        ),
                                        const SizedBox(height: 2),
                                        Row(
                                          children: [
                                            Text(
                                              'Voices ',
                                              style: TextStyle(
                                                fontSize: 12,
                                                color: colorScheme.onSurfaceVariant,
                                              ),
                                            ),
                                            Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                                              decoration: BoxDecoration(
                                                color: colorScheme.primaryContainer,
                                                borderRadius: AniSurfaceStyle.badgeBorderRadiusOf(context),
                                              ),
                                              child: Text(
                                                node.currentCharacterName,
                                                style: TextStyle(
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.bold,
                                                  color: colorScheme.onPrimaryContainer,
                                                ),
                                              ),
                                            ),
                                            Text(
                                              ' in this show',
                                              style: TextStyle(
                                                fontSize: 12,
                                                color: colorScheme.onSurfaceVariant,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 14),

                              // Iconic Roles in Other Anime
                              Text(
                                'Iconic Roles in Other Shows (${node.iconicRoles.length})',
                                style: theme.textTheme.labelMedium?.copyWith(
                                  fontWeight: FontWeight.bold,
                                  color: colorScheme.primary,
                                ),
                              ),
                              const SizedBox(height: 8),

                              SizedBox(
                                height: 110,
                                child: ListView.separated(
                                  scrollDirection: Axis.horizontal,
                                  itemCount: node.iconicRoles.length,
                                  separatorBuilder: (_, _) => const SizedBox(width: 10),
                                  itemBuilder: (context, rIdx) {
                                    final role = node.iconicRoles[rIdx];
                                    return InkWell(
                                      borderRadius: AniSurfaceStyle.mediaBorderRadiusOf(
                          context,
                          compact: true,
                        ),
                                      onTap: () {
                                        Navigator.of(context).pop();
                                        context.push(AppRoutes.animeDetailRoute(role.animeId));
                                      },
                                      child: Container(
                                        width: 170,
                                        padding: const EdgeInsets.all(8),
                                        decoration: AppSurfaces.panelDecoration(context),
                                        child: Row(
                                          children: [
                                            ClipRRect(
                                              borderRadius: AniSurfaceStyle.mediaBorderRadiusOf(context, compact: true),
                                              child: SizedBox(
                                                width: 44,
                                                height: 64,
                                                child: AniNetworkImage(
                                                  imageUrl: role.characterImage ?? role.animeCover ?? '',
                                                  memCacheWidth: 140,
                                                  fit: BoxFit.cover,
                                                  showRetryOnError: false,
                                                  errorWidget: Container(color: colorScheme.surface),
                                                ),
                                              ),
                                            ),
                                            const SizedBox(width: 10),
                                            Expanded(
                                              child: Column(
                                                crossAxisAlignment: CrossAxisAlignment.start,
                                                mainAxisAlignment: MainAxisAlignment.center,
                                                children: [
                                                  Text(
                                                    role.characterName,
                                                    maxLines: 1,
                                                    overflow: TextOverflow.ellipsis,
                                                    style: const TextStyle(
                                                      fontSize: 12,
                                                      fontWeight: FontWeight.bold,
                                                    ),
                                                  ),
                                                  const SizedBox(height: 2),
                                                  Text(
                                                    role.animeTitle,
                                                    maxLines: 2,
                                                    overflow: TextOverflow.ellipsis,
                                                    style: TextStyle(
                                                      fontSize: 10,
                                                      color: colorScheme.onSurfaceVariant,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    );
                  },
                  loading: () => const Center(child: CircularProgressIndicator()),
                  error: (err, _) => ErrorStateWidget.fromError(
                    error: err,
                    compact: true,
                    subject: 'voice actor constellation',
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
