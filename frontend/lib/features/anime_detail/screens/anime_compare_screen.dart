import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/constants/app_breakpoints.dart';
import 'package:anitrack/core/router/routes.dart';
import 'package:anitrack/features/anime_detail/models/anime_compare_model.dart';
import 'package:anitrack/features/anime_detail/providers/anime_compare_provider.dart';
import 'package:anitrack/shared/design_system/design_system.dart';
import 'package:anitrack/shared/widgets/error_state.dart';
import 'package:anitrack/shared/widgets/loading_shimmer.dart';

class AnimeCompareScreen extends ConsumerStatefulWidget {
  final int? initialId1;
  final int? initialId2;

  const AnimeCompareScreen({
    super.key,
    this.initialId1,
    this.initialId2,
  });

  @override
  ConsumerState<AnimeCompareScreen> createState() => _AnimeCompareScreenState();
}

class _AnimeCompareScreenState extends ConsumerState<AnimeCompareScreen> {
  late int _id1;
  late int _id2;

  @override
  void initState() {
    super.initState();
    _id1 = widget.initialId1 ?? 1;
    _id2 = widget.initialId2 ?? 2;
    if (_id1 == _id2) _id2 = _id1 + 1;
  }

  void _swap() {
    setState(() {
      final tmp = _id1;
      _id1 = _id2;
      _id2 = tmp;
    });
  }

  @override
  Widget build(BuildContext context) {
    final pair = (_id1, _id2);
    final compAsync = ref.watch(animeCompareProvider(pair));
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Anime Versus Matrix'),
        actions: [
          IconButton(
            tooltip: 'Swap Sides',
            icon: const Icon(Symbols.swap_horiz),
            onPressed: _swap,
          ),
          IconButton(
            tooltip: 'Refresh Comparison',
            icon: const Icon(Symbols.refresh),
            onPressed: () => ref.invalidate(animeCompareProvider(pair)),
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: AppBreakpoints.maxContentWidth),
          child: compAsync.when(
            loading: () => const Padding(
              padding: EdgeInsets.all(24),
              child: ShimmerAdminListSkeleton(itemCount: 4),
            ),
            error: (e, _) => ErrorStateWidget.fromError(
              error: e,
              subject: 'anime comparison',
              onRetry: () => ref.invalidate(animeCompareProvider(pair)),
            ),
            data: (data) => SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Head-to-Head Cards Row
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: _buildAnimeHeader(context, data.anime1, isPrimarySide: true)),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 40),
                        child: Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: colorScheme.surfaceContainerHighest,
                            border: Border.all(color: colorScheme.outlineVariant.withValues(alpha: 0.4)),
                          ),
                          child: Text(
                            'VS',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w900,
                              color: colorScheme.primary,
                            ),
                          ),
                        ),
                      ),
                      Expanded(child: _buildAnimeHeader(context, data.anime2, isPrimarySide: false)),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // Verdict Banner
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          colorScheme.primaryContainer.withValues(alpha: 0.25),
                          colorScheme.surfaceContainerHighest.withValues(alpha: 0.4),
                        ],
                      ),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: colorScheme.primary.withValues(alpha: 0.35),
                        width: 1.2,
                      ),
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: colorScheme.primary.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(Symbols.award_star, color: colorScheme.primary, size: 24),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'AniTrack Comparison Verdict',
                                style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                data.verdict,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),

                  // Side-by-Side Comparison Metrics
                  Card(
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                      side: BorderSide(color: colorScheme.outlineVariant.withValues(alpha: 0.4)),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Head-to-Head Metric Matrix',
                            style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                          ),
                          const SizedBox(height: 16),

                          _buildMetricRow(
                            label: 'Community Score',
                            val1: data.anime1.score != null ? '${data.anime1.score}%' : 'N/A',
                            val2: data.anime2.score != null ? '${data.anime2.score}%' : 'N/A',
                            ratio1: (data.anime1.score ?? 50) / 100,
                            ratio2: (data.anime2.score ?? 50) / 100,
                            winnerId: data.scoreWinnerId,
                            id1: data.anime1.id,
                            id2: data.anime2.id,
                            colorScheme: colorScheme,
                          ),
                          const Divider(height: 24),

                          _buildMetricRow(
                            label: 'Community Popularity',
                            val1: data.anime1.popularity != null ? '${data.anime1.popularity}' : 'N/A',
                            val2: data.anime2.popularity != null ? '${data.anime2.popularity}' : 'N/A',
                            ratio1: (data.anime1.popularity ?? 1) /
                                ((data.anime1.popularity ?? 1) + (data.anime2.popularity ?? 1)),
                            ratio2: (data.anime2.popularity ?? 1) /
                                ((data.anime1.popularity ?? 1) + (data.anime2.popularity ?? 1)),
                            winnerId: data.popularityWinnerId,
                            id1: data.anime1.id,
                            id2: data.anime2.id,
                            colorScheme: colorScheme,
                          ),
                          const Divider(height: 24),

                          _buildMetricRow(
                            label: 'Episode Count',
                            val1: '${data.anime1.episodes ?? "?"} eps',
                            val2: '${data.anime2.episodes ?? "?"} eps',
                            ratio1: (data.anime1.episodes ?? 12) /
                                ((data.anime1.episodes ?? 12) + (data.anime2.episodes ?? 12)),
                            ratio2: (data.anime2.episodes ?? 12) /
                                ((data.anime1.episodes ?? 12) + (data.anime2.episodes ?? 12)),
                            winnerId: data.episodesWinnerId,
                            id1: data.anime1.id,
                            id2: data.anime2.id,
                            colorScheme: colorScheme,
                          ),
                          const Divider(height: 24),

                          _buildMetricRow(
                            label: 'Estimated Watch Time',
                            val1: '${data.anime1.totalHours} hrs',
                            val2: '${data.anime2.totalHours} hrs',
                            ratio1: data.anime1.totalHours /
                                (data.anime1.totalHours + data.anime2.totalHours + 0.1),
                            ratio2: data.anime2.totalHours /
                                (data.anime1.totalHours + data.anime2.totalHours + 0.1),
                            winnerId: null,
                            id1: data.anime1.id,
                            id2: data.anime2.id,
                            colorScheme: colorScheme,
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),

                  // Comparative Studios & Metadata
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: _buildMetaCard(
                          title: 'Studios & Format',
                          lines: [
                            'Format: ${data.anime1.format ?? "TV"}',
                            'Year: ${data.anime1.seasonYear ?? "Unknown"}',
                            'Studios: ${data.anime1.studios.join(", ").ifEmpty("Unknown")}',
                          ],
                          colorScheme: colorScheme,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _buildMetaCard(
                          title: 'Studios & Format',
                          lines: [
                            'Format: ${data.anime2.format ?? "TV"}',
                            'Year: ${data.anime2.seasonYear ?? "Unknown"}',
                            'Studios: ${data.anime2.studios.join(", ").ifEmpty("Unknown")}',
                          ],
                          colorScheme: colorScheme,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildAnimeHeader(BuildContext context, AnimeComparisonItemModel anime, {required bool isPrimarySide}) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final color = isPrimarySide ? colorScheme.primary : colorScheme.tertiary;

    return Column(
      children: [
        InkWell(
          onTap: () => context.push(AppRoutes.animeDetailRoute(anime.id)),
          borderRadius: BorderRadius.circular(12),
          child: Stack(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: SizedBox(
                  height: 170,
                  width: double.infinity,
                  child: CachedNetworkImage(
                    imageUrl: anime.coverImage ?? '',
                    fit: BoxFit.cover,
                    errorWidget: (_, _, _) => Container(
                      color: colorScheme.surfaceContainerHigh,
                      child: const Icon(Symbols.movie, size: 36),
                    ),
                  ),
                ),
              ),
              Positioned(
                bottom: 6,
                right: 6,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: Colors.black87,
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    anime.score != null ? anime.score!.toStringAsFixed(0) : '-',
                    style: const TextStyle(fontSize: 10, color: Colors.white, fontWeight: FontWeight.bold),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Text(
          anime.title,
          textAlign: TextAlign.center,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 4),
        AniButton.tonal(
          size: AniButtonSize.small,
          label: 'View Detail',
          icon: Symbols.open_in_new,
          customColor: color,
          onPressed: () => context.push(AppRoutes.animeDetailRoute(anime.id)),
        ),
      ],
    );
  }

  Widget _buildMetricRow({
    required String label,
    required String val1,
    required String val2,
    required double ratio1,
    required double ratio2,
    required int? winnerId,
    required int id1,
    required int id2,
    required ColorScheme colorScheme,
  }) {
    final win1 = winnerId == id1;
    final win2 = winnerId == id2;

    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                if (win1) const Icon(Symbols.crown, size: 14, color: Colors.amber),
                const SizedBox(width: 4),
                Text(
                  val1,
                  style: TextStyle(
                    fontWeight: win1 ? FontWeight.w900 : FontWeight.w600,
                    color: win1 ? colorScheme.primary : colorScheme.onSurface,
                  ),
                ),
              ],
            ),
            Text(
              label,
              style: TextStyle(fontSize: 12, color: colorScheme.onSurfaceVariant),
            ),
            Row(
              children: [
                Text(
                  val2,
                  style: TextStyle(
                    fontWeight: win2 ? FontWeight.w900 : FontWeight.w600,
                    color: win2 ? colorScheme.tertiary : colorScheme.onSurface,
                  ),
                ),
                const SizedBox(width: 4),
                if (win2) const Icon(Symbols.crown, size: 14, color: Colors.amber),
              ],
            ),
          ],
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: SizedBox(
            height: 6,
            child: Row(
              children: [
                Expanded(
                  flex: (ratio1 * 100).toInt().clamp(1, 99),
                  child: Container(color: colorScheme.primary),
                ),
                const SizedBox(width: 2),
                Expanded(
                  flex: (ratio2 * 100).toInt().clamp(1, 99),
                  child: Container(color: colorScheme.tertiary),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildMetaCard({
    required String title,
    required List<String> lines,
    required ColorScheme colorScheme,
  }) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.3),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colorScheme.outlineVariant.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
          const SizedBox(height: 6),
          ...lines.map((l) => Text(l, style: const TextStyle(fontSize: 11, height: 1.4))),
        ],
      ),
    );
  }
}

extension StringFallback on String {
  String ifEmpty(String fallback) => trim().isEmpty ? fallback : this;
}
