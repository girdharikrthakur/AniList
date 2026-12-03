import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/utils/external_url_launcher.dart';
import 'package:anitrack/features/anime_detail/models/anime_detail_model.dart';
import 'package:anitrack/shared/design_system/design_system.dart';
import 'package:anitrack/shared/widgets/glass_container.dart';

class SourceMaterialBridgeCard extends StatelessWidget {
  final AnimeDetailModel anime;

  const SourceMaterialBridgeCard({
    super.key,
    required this.anime,
  });

  Future<void> _launchUrl(BuildContext context, String urlString) =>
      safeLaunchExternalUrl(urlString, context: context);

  void _searchMangaDex(BuildContext context) {
    final q = Uri.encodeComponent(anime.titleEnglish ?? anime.titleRomaji);
    _launchUrl(context, 'https://mangadex.org/search?q=$q');
  }

  @override
  Widget build(BuildContext context) {
    if (!anime.hasMangaBridge) return const SizedBox.shrink();

    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final sourceType = anime.mangaSourceType ?? 'Manga';
    final startChapter = anime.mangaStartChapter;
    final startVol = anime.mangaStartVolume;
    final adaptedRange = anime.mangaAdaptedRange;
    final skippedNotes = anime.mangaSkippedNotes;
    final notes = anime.mangaAdaptationNotes;
    final isVerified = anime.isContinuationVerified;
    final hasChapterInfo =
        (startChapter != null && startChapter.isNotEmpty) ||
        (adaptedRange != null && adaptedRange.isNotEmpty);

    return GlassContainer(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      borderRadius: BorderRadius.circular(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header (aligned with BingePlannerCard design tokens)
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: colorScheme.primary.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(
                      Symbols.auto_stories,
                      color: colorScheme.primary,
                      size: 18,
                      fill: 1,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Where Anime Left Off',
                          style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          isVerified
                              ? 'Verified continuation point'
                              : 'Source material reference',
                          style: TextStyle(fontSize: 11, color: colorScheme.onSurfaceVariant),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                    decoration: AppSurfaces.panelDecoration(
                      context,
                      radius: 8,
                      borderColor: (isVerified ? Colors.green : colorScheme.primary)
                          .withValues(alpha: 0.35),
                    ),
                    child: Text(
                      isVerified
                          ? '${sourceType.toUpperCase()} · VERIFIED'
                          : sourceType.toUpperCase(),
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.4,
                        color: isVerified ? Colors.green.shade600 : colorScheme.primary,
                      ),
                    ),
                  ),
                ],
              ),

              // Continuation Chapter Highlight
              if (startChapter != null && startChapter.isNotEmpty) ...[
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                  decoration: BoxDecoration(
                    color: colorScheme.primary.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: colorScheme.primary.withValues(alpha: 0.24)),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Symbols.bookmark_added,
                        color: colorScheme.primary,
                        size: 17,
                        fill: 1,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'START READING FROM',
                              style: TextStyle(
                                fontSize: 9.5,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 0.6,
                                color: colorScheme.onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(height: 1),
                            Text(
                              'Chapter $startChapter${startVol != null && startVol.isNotEmpty ? " · Volume $startVol" : ""}',
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w800,
                                color: colorScheme.primary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],

              // Adapted Range
              if (adaptedRange != null && adaptedRange.isNotEmpty) ...[
                const SizedBox(height: 8),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: AppSurfaces.panelDecoration(context, radius: 10),
                  child: Row(
                    children: [
                      Icon(Symbols.menu_book, size: 15, color: colorScheme.onSurfaceVariant),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Adapted Range: $adaptedRange',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: colorScheme.onSurface,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],

              // Honest Unverified State (no fabricated chapter estimates)
              if (!hasChapterInfo) ...[
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                  decoration: AppSurfaces.panelDecoration(context, radius: 10),
                  child: Row(
                    children: [
                      Icon(Symbols.help_outline, size: 15, color: colorScheme.onSurfaceVariant),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Exact continuation chapter not yet verified. Open the linked source below.',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],

              // Skipped / Omitted Chapters Notes
              if (skippedNotes != null && skippedNotes.isNotEmpty) ...[
                const SizedBox(height: 8),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                  decoration: BoxDecoration(
                    color: Colors.amber.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: Colors.amber.withValues(alpha: 0.3)),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 1),
                        child: Icon(Symbols.warning_amber, size: 15, color: Colors.amber.shade700),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Skipped in anime: $skippedNotes',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: colorScheme.onSurface,
                            height: 1.35,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],

              // Adaptation Notes
              if (notes != null && notes.isNotEmpty) ...[
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: AppSurfaces.panelDecoration(context, radius: 10),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 1),
                        child: Icon(Symbols.info, size: 15, color: colorScheme.onSurfaceVariant),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          notes,
                          style: TextStyle(
                            fontSize: 11.5,
                            color: colorScheme.onSurfaceVariant,
                            height: 1.4,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 12),
            ],
          ),

          // Action Buttons (anchored at bottom for equal-height bento cards; avoids LayoutBuilder for IntrinsicHeight compatibility)
          _buildActionButtons(context),
        ],
      ),
    );
  }

  Widget _buildActionButtons(BuildContext context) {
    final hasOfficial = anime.mangaReadUrl != null && anime.mangaReadUrl!.isNotEmpty;
    if (!hasOfficial) {
      return AniButton.tonal(
        size: AniButtonSize.small,
        isFullWidth: true,
        label: 'Search on MangaDex',
        icon: Symbols.search,
        onPressed: () => _searchMangaDex(context),
      );
    }

    if (MediaQuery.sizeOf(context).width < 380) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AniButton.primary(
            size: AniButtonSize.small,
            isFullWidth: true,
            label: 'Official Reader',
            icon: Symbols.open_in_new,
            onPressed: () => _launchUrl(context, anime.mangaReadUrl!),
          ),
          const SizedBox(height: 8),
          AniButton.outline(
            size: AniButtonSize.small,
            isFullWidth: true,
            label: 'Search on MangaDex',
            icon: Symbols.search,
            onPressed: () => _searchMangaDex(context),
          ),
        ],
      );
    }

    return Row(
      children: [
        Expanded(
          child: AniButton.primary(
            size: AniButtonSize.small,
            isFullWidth: true,
            label: 'Official Reader',
            icon: Symbols.open_in_new,
            onPressed: () => _launchUrl(context, anime.mangaReadUrl!),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: AniButton.outline(
            size: AniButtonSize.small,
            isFullWidth: true,
            label: 'Search on MangaDex',
            icon: Symbols.search,
            onPressed: () => _searchMangaDex(context),
          ),
        ),
      ],
    );
  }
}
