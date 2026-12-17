import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/providers/dio_provider.dart';
import 'package:anitrack/shared/design_system/design_system.dart';
import 'package:anitrack/shared/models/anime_model.dart';
import 'package:anitrack/shared/widgets/ani_network_image.dart';

/// Shared catalog search dialog returning an [AnimeModel] selected by the user.
class AnimeCatalogPickerDialog {
  AnimeCatalogPickerDialog._();

  static Future<AnimeModel?> show(
    BuildContext context,
    WidgetRef ref, {
    String title = 'Select Anime',
    String hintText = 'Search anime title...',
    List<AnimeModel> initialSuggestions = const [],
  }) {
    final dio = ref.read(dioProvider);
    final queryCtrl = TextEditingController();
    List<AnimeModel> results = List<AnimeModel>.from(initialSuggestions);
    String? searchError;
    bool searching = false;
    bool hasSearched = false;

    Future<void> runSearch(
      BuildContext ctx,
      void Function(void Function()) setModalState,
    ) async {
      final q = queryCtrl.text.trim();
      if (q.isEmpty) return;
      setModalState(() {
        searching = true;
        searchError = null;
        hasSearched = true;
      });
      try {
        final res = await dio.get(
          '/search',
          queryParameters: {'q': q, 'per_page': 20},
        );
        if (!ctx.mounted) return;
        final rawItems = (res.data as Map<String, dynamic>)['items'] as List<dynamic>? ?? [];
        setModalState(() {
          results = rawItems
              .whereType<Map<String, dynamic>>()
              .map(AnimeModel.fromJson)
              .toList();
          searching = false;
        });
      } catch (_) {
        if (!ctx.mounted) return;
        setModalState(() {
          searchError = 'Failed to search catalog. Please try again.';
          searching = false;
        });
      }
    }

    return AniDialog.show<AnimeModel>(
      context: context,
      icon: Symbols.movie_filter,
      title: title,
      maxWidth: 480,
      child: StatefulBuilder(
        builder: (ctx, setModalState) {
          final theme = Theme.of(ctx);
          final cs = theme.colorScheme;
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AniTextField(
                controller: queryCtrl,
                hintText: hintText,
                prefixIcon: Symbols.search,
                onSubmitted: (_) => runSearch(ctx, setModalState),
                suffix: IconButton(
                  tooltip: 'Search',
                  icon: searching
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Symbols.arrow_forward),
                  onPressed: searching ? null : () => runSearch(ctx, setModalState),
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                height: 270,
                child: searchError != null
                    ? Center(
                        child: Text(
                          searchError!,
                          textAlign: TextAlign.center,
                          style: TextStyle(color: cs.error),
                        ),
                      )
                    : results.isEmpty
                        ? Center(
                            child: Text(
                              hasSearched
                                  ? 'No anime matched that search.'
                                  : 'Type a title and press Enter to search.',
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: cs.onSurfaceVariant,
                              ),
                            ),
                          )
                        : ListView.separated(
                            itemCount: results.length,
                            separatorBuilder: (_, _) => const SizedBox(height: 6),
                            itemBuilder: (_, idx) {
                              final anime = results[idx];
                              final thumbUrl = anime.coverImageMedium ?? anime.coverImageLarge;
                              final scoreLabel = anime.avgScore != null
                                  ? '${anime.avgScore!.round()}%'
                                  : 'NR';
                              return InkWell(
                                borderRadius: AniSurfaceStyle.panelBorderRadiusOf(ctx),
                                onTap: () => Navigator.of(ctx, rootNavigator: true).pop(anime),
                                child: Container(
                                  padding: const EdgeInsets.all(8),
                                  decoration: AppSurfaces.panelDecoration(
                                    ctx,
                                  ),
                                  child: Row(
                                    children: [
                                      ClipRRect(
                                        borderRadius: AniSurfaceStyle.mediaBorderRadiusOf(
                                          ctx,
                                          compact: true,
                                        ),
                                        child: SizedBox(
                                          width: 38,
                                          height: 52,
                                          child: thumbUrl != null && thumbUrl.isNotEmpty
                                              ? AniNetworkImage(
                                                  imageUrl: thumbUrl,
                                                  memCacheWidth: 120,
                                                  fit: BoxFit.cover,
                                                  showRetryOnError: false,
                                                  errorWidget: Container(
                                                    color: cs.surfaceContainerHigh,
                                                    child: const Icon(Symbols.movie, size: 18),
                                                  ),
                                                )
                                              : Container(
                                                  color: cs.surfaceContainerHigh,
                                                  child: const Icon(Symbols.movie, size: 18),
                                                ),
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              anime.displayTitle,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: theme.textTheme.titleSmall?.copyWith(
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              '${anime.format ?? 'ANIME'} · ${anime.seasonYear ?? '—'} · Score $scoreLabel',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: theme.textTheme.bodySmall?.copyWith(
                                                color: cs.onSurfaceVariant,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      Icon(Symbols.chevron_right, size: 18, color: cs.onSurfaceVariant),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
              ),
            ],
          );
        },
      ),
      actions: [
        AniButton.ghost(
          onPressed: () => Navigator.of(context, rootNavigator: true).pop(),
          label: 'Cancel',
        ),
      ],
    ).whenComplete(() {
      Future.delayed(const Duration(milliseconds: 300), queryCtrl.dispose);
    });
  }
}
