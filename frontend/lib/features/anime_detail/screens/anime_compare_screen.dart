import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/l10n/app_locale.dart';
import 'package:anitrack/core/router/routes.dart';
import 'package:anitrack/features/anime_detail/models/anime_compare_model.dart';
import 'package:anitrack/features/anime_detail/providers/anime_compare_provider.dart';
import 'package:anitrack/features/discover/providers/discover_providers.dart';
import 'package:anitrack/shared/design_system/design_system.dart';
import 'package:anitrack/shared/models/anime_model.dart';
import 'package:anitrack/shared/widgets/ani_network_image.dart';
import 'package:anitrack/shared/widgets/anime_catalog_picker_dialog.dart';
import 'package:anitrack/shared/widgets/error_state.dart';
import 'package:anitrack/shared/widgets/glass_container.dart';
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
  int? _id1;
  int? _id2;
  AnimeModel? _selectedAnime1;
  AnimeModel? _selectedAnime2;
  late bool _hasStarted;

  @override
  void initState() {
    super.initState();
    _id1 = widget.initialId1;
    _id2 = widget.initialId2;
    _hasStarted = _id1 != null && _id2 != null && _id1 != _id2;
  }

  void _swap() {
    setState(() {
      final tmpId = _id1;
      _id1 = _id2;
      _id2 = tmpId;
      final tmpAnime = _selectedAnime1;
      _selectedAnime1 = _selectedAnime2;
      _selectedAnime2 = tmpAnime;
    });
  }

  Future<void> _pickAnime({required bool isPrimarySide}) async {
    final trending = ref.read(discoverBundleProvider).valueOrNull?.trending ?? const <AnimeModel>[];
    final picked = await AnimeCatalogPickerDialog.show(
      context,
      ref,
      title: isPrimarySide ? 'Select Left Contender' : 'Select Right Contender',
      initialSuggestions: trending.take(10).toList(),
    );
    if (picked == null || !mounted) return;
    final otherId = isPrimarySide ? _id2 : _id1;
    if (picked.id == otherId) {
      InAppNotification.info(context, 'Choose two different anime titles to compare.');
      return;
    }
    setState(() {
      if (isPrimarySide) {
        _id1 = picked.id;
        _selectedAnime1 = picked;
      } else {
        _id2 = picked.id;
        _selectedAnime2 = picked;
      }
    });
  }

  void _startComparison([AnimeModel? a1, AnimeModel? a2]) {
    if (a1 != null && a2 != null) {
      if (a1.id == a2.id) {
        InAppNotification.info(context, 'Choose two different anime titles to compare.');
        return;
      }
      setState(() {
        _selectedAnime1 = a1;
        _selectedAnime2 = a2;
        _id1 = a1.id;
        _id2 = a2.id;
        _hasStarted = true;
      });
      return;
    }

    if (_id1 == null || _id2 == null) {
      InAppNotification.warning(context, 'Pick both contenders before starting the comparison.');
      return;
    }
    if (_id1 == _id2) {
      InAppNotification.info(context, 'Choose two different anime titles to compare.');
      return;
    }
    setState(() => _hasStarted = true);
  }

  double _safeRatio(num? a, num? b, {double fallback = 0.5}) {
    final v1 = (a ?? 0).toDouble();
    final v2 = (b ?? 0).toDouble();
    final sum = v1 + v2;
    if (sum <= 0 || !sum.isFinite) return fallback;
    return (v1 / sum).clamp(0.01, 0.99);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    if (!_hasStarted || _id1 == null || _id2 == null) {
      return Scaffold(
        appBar: AppBar(
          title: Text(context.l10n.compareMatrixTitle),
          actions: [
            if (_id1 != null || _id2 != null)
              IconButton(
                tooltip: context.l10n.compareSwapSides,
                icon: const Icon(Symbols.swap_horiz),
                onPressed: _swap,
              ),
          ],
        ),
        body: _buildStartSetupView(context),
      );
    }

    final pair = (_id1!, _id2!);
    final compAsync = ref.watch(animeCompareProvider(pair));

    return Scaffold(
      appBar: AppBar(
        title: Text(context.l10n.compareMatrixTitle),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 4),
            child: AniButton.ghost(
              size: AniButtonSize.small,
              icon: Symbols.tune,
              label: 'New Matchup',
              onPressed: () => setState(() => _hasStarted = false),
            ),
          ),
          IconButton(
            tooltip: context.l10n.compareSwapSides,
            icon: const Icon(Symbols.swap_horiz),
            onPressed: _swap,
          ),
          IconButton(
            tooltip: context.l10n.compareRefresh,
            icon: const Icon(Symbols.refresh),
            onPressed: () => ref.invalidate(animeCompareProvider(pair)),
          ),
        ],
      ),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: AniSurfaceStyle.maxContentWidthOf(context),
          ),
          child: compAsync.when(
            loading: () => const Padding(
              padding: EdgeInsets.all(24),
              child: ShimmerAdminListSkeleton(itemCount: 4),
            ),
            error: (e, _) => ErrorStateWidget.fromError(
              error: e,
              subject: 'anime comparison',
              onRetry: () => ref.invalidate(animeCompareProvider(pair)),
              secondaryLabel: 'Pick Anime',
              onSecondaryAction: () => _pickAnime(isPrimarySide: true),
            ),
            data: (data) => SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Head-to-Head Anime Headers (UI-DEF-09: Min-width constraint)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(minWidth: 120),
                          child: _buildAnimeHeader(context, data.anime1, isPrimarySide: true),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 40),
                        child: Container(
                          padding: const EdgeInsets.all(9),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: AppSurfaces.panelGradient(context),
                            boxShadow: AppShadows.elevation1(context),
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
                      Expanded(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(minWidth: 120),
                          child: _buildAnimeHeader(context, data.anime2, isPrimarySide: false),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // Verdict Banner
                  GlassContainer(
                    gradient: AppSurfaces.cardGradient(context, accentColor: colorScheme.primary),
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: colorScheme.primary.withValues(alpha: 0.14),
                            borderRadius: AniSurfaceStyle.mediaBorderRadiusOf(
                              context,
                              compact: true,
                            ),
                          ),
                          child: Icon(Symbols.military_tech, color: colorScheme.primary, size: 24),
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
                  GlassContainer(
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
                          val1: data.anime1.score != null ? '${data.anime1.score!.round()}%' : 'N/A',
                          val2: data.anime2.score != null ? '${data.anime2.score!.round()}%' : 'N/A',
                          ratio1: _safeRatio(data.anime1.score ?? 50, data.anime2.score ?? 50),
                          ratio2: _safeRatio(data.anime2.score ?? 50, data.anime1.score ?? 50),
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
                          ratio1: _safeRatio(data.anime1.popularity ?? 1, data.anime2.popularity ?? 1),
                          ratio2: _safeRatio(data.anime2.popularity ?? 1, data.anime1.popularity ?? 1),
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
                          ratio1: _safeRatio(data.anime1.episodes ?? 12, data.anime2.episodes ?? 12),
                          ratio2: _safeRatio(data.anime2.episodes ?? 12, data.anime1.episodes ?? 12),
                          winnerId: data.episodesWinnerId,
                          id1: data.anime1.id,
                          id2: data.anime2.id,
                          colorScheme: colorScheme,
                        ),
                        const Divider(height: 24),

                        _buildMetricRow(
                          label: 'Estimated Watch Time',
                          val1: data.anime1.totalHours > 0 ? '${data.anime1.totalHours} hrs' : 'N/A',
                          val2: data.anime2.totalHours > 0 ? '${data.anime2.totalHours} hrs' : 'N/A',
                          ratio1: _safeRatio(data.anime1.totalHours, data.anime2.totalHours),
                          ratio2: _safeRatio(data.anime2.totalHours, data.anime1.totalHours),
                          winnerId: null,
                          id1: data.anime1.id,
                          id2: data.anime2.id,
                          colorScheme: colorScheme,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),

                  // Comparative Studios & Metadata
                  LayoutBuilder(
                    builder: (ctx, constraints) {
                      final card1 = _buildMetaCard(
                        ctx,
                        title: '${data.anime1.title} · Info',
                        lines: [
                          'Format: ${data.anime1.format ?? "TV"}',
                          'Year: ${data.anime1.seasonYear ?? "Unknown"}',
                          'Studios: ${data.anime1.studios.join(", ").ifEmpty("Unknown")}',
                        ],
                      );
                      final card2 = _buildMetaCard(
                        ctx,
                        title: '${data.anime2.title} · Info',
                        lines: [
                          'Format: ${data.anime2.format ?? "TV"}',
                          'Year: ${data.anime2.seasonYear ?? "Unknown"}',
                          'Studios: ${data.anime2.studios.join(", ").ifEmpty("Unknown")}',
                        ],
                      );
                      if (constraints.maxWidth < 460) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [card1, const SizedBox(height: 12), card2],
                        );
                      }
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(child: card1),
                          const SizedBox(width: 12),
                          Expanded(child: card2),
                        ],
                      );
                    },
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
    final cover = resolveMediaUrl(anime.coverImage);

    return Column(
      children: [
        InkWell(
          onTap: () => context.push(AppRoutes.animeDetailRoute(anime.id)),
          borderRadius: AniSurfaceStyle.mediaBorderRadiusOf(context),
          child: Stack(
            children: [
              ClipRRect(
                borderRadius: AniSurfaceStyle.mediaBorderRadiusOf(context),
                child: SizedBox(
                  height: 170,
                  width: double.infinity,
                  child: cover != null && cover.isNotEmpty
                      ? AniNetworkImage(
                          imageUrl: cover,
                          memCacheWidth: 360,
                          fit: BoxFit.cover,
                          showRetryOnError: false,
                          errorWidget: Container(
                            color: colorScheme.surfaceContainerHigh,
                            child: const Icon(Symbols.movie, size: 36),
                          ),
                        )
                      : Container(
                          color: colorScheme.surfaceContainerHigh,
                          child: const Icon(Symbols.movie, size: 36),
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
                    borderRadius: AniSurfaceStyle.badgeBorderRadiusOf(context),
                  ),
                  child: Text(
                    anime.score != null ? '${anime.score!.round()}%' : 'NR',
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
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          alignment: WrapAlignment.center,
          children: [
            AniButton.tonal(
              size: AniButtonSize.small,
              label: 'Change',
              icon: Symbols.search,
              customColor: color,
              onPressed: () => _pickAnime(isPrimarySide: isPrimarySide),
            ),
            AniButton.ghost(
              size: AniButtonSize.small,
              label: 'Details',
              icon: Symbols.open_in_new,
              onPressed: () => context.push(AppRoutes.animeDetailRoute(anime.id)),
            ),
          ],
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
                  flex: (ratio1.isFinite ? ratio1 * 100 : 50).round().clamp(1, 99),
                  child: Container(color: colorScheme.primary),
                ),
                const SizedBox(width: 2),
                Expanded(
                  flex: (ratio2.isFinite ? ratio2 * 100 : 50).round().clamp(1, 99),
                  child: Container(color: colorScheme.tertiary),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildMetaCard(
    BuildContext context, {
    required String title,
    required List<String> lines,
  }) {
    final theme = Theme.of(context);
    return GlassContainer(
      borderRadius: AniSurfaceStyle.panelBorderRadiusOf(context),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelMedium?.copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 6),
          ...lines.map(
            (l) => Text(
              l,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(height: 1.4),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStartSetupView(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final trending = ref.watch(discoverBundleProvider).valueOrNull?.trending ?? const <AnimeModel>[];
    final canStart = _id1 != null && _id2 != null && _id1 != _id2;

    final quickPairs = <(AnimeModel, AnimeModel)>[];
    for (int i = 0; i + 1 < trending.length && quickPairs.length < 3; i += 2) {
      if (trending[i].id != trending[i + 1].id) {
        quickPairs.add((trending[i], trending[i + 1]));
      }
    }

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 880),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              GlassContainer(
                gradient: AppSurfaces.cardGradient(context, accentColor: colorScheme.primary),
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: colorScheme.primary.withValues(alpha: 0.14),
                            borderRadius: AniSurfaceStyle.mediaBorderRadiusOf(
                              context,
                              compact: true,
                            ),
                          ),
                          child: Icon(Symbols.swords, color: colorScheme.primary, size: 22),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Start Versus Comparison',
                                style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Select two anime contenders below to launch a side-by-side stats, score, and studio showdown.',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),

              LayoutBuilder(
                builder: (ctx, constraints) {
                  final stacked = constraints.maxWidth < 540;
                  final card1 = _buildSetupContenderCard(
                    ctx,
                    slotLabel: 'Contender 1',
                    selected: _selectedAnime1,
                    accent: colorScheme.primary,
                    onPick: () => _pickAnime(isPrimarySide: true),
                  );
                  final card2 = _buildSetupContenderCard(
                    ctx,
                    slotLabel: 'Contender 2',
                    selected: _selectedAnime2,
                    accent: colorScheme.tertiary,
                    onPick: () => _pickAnime(isPrimarySide: false),
                  );
                  final vsOrb = Center(
                    child: InkWell(
                      onTap: _swap,
                      borderRadius: BorderRadius.circular(999),
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: AppSurfaces.panelGradient(ctx),
                          boxShadow: AppShadows.elevation1(ctx),
                        ),
                        child: Text(
                          'VS',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w900,
                            color: colorScheme.primary,
                          ),
                        ),
                      ),
                    ),
                  );

                  if (stacked) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        card1,
                        Padding(padding: const EdgeInsets.symmetric(vertical: 10), child: vsOrb),
                        card2,
                      ],
                    );
                  }
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(child: card1),
                      Padding(padding: const EdgeInsets.symmetric(horizontal: 14), child: vsOrb),
                      Expanded(child: card2),
                    ],
                  );
                },
              ),
              const SizedBox(height: 18),

              Center(
                child: AniButton.primary(
                  icon: Symbols.swords,
                  label: 'Start Comparison',
                  onPressed: canStart ? () => _startComparison() : null,
                ),
              ),

              if (quickPairs.isNotEmpty) ...[
                const SizedBox(height: 28),
                Text(
                  'Quick Trending Matchups',
                  style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 10),
                ...quickPairs.map((pair) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: InkWell(
                      borderRadius: AniSurfaceStyle.panelBorderRadiusOf(context),
                      onTap: () => _startComparison(pair.$1, pair.$2),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        decoration: AppSurfaces.panelDecoration(context, radius: 14),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                '${pair.$1.displayTitle}  vs  ${pair.$2.displayTitle}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Icon(Symbols.arrow_forward, size: 18, color: colorScheme.primary),
                          ],
                        ),
                      ),
                    ),
                  );
                }),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSetupContenderCard(
    BuildContext context, {
    required String slotLabel,
    required AnimeModel? selected,
    required Color accent,
    required VoidCallback onPick,
  }) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final cover = selected?.coverImageLarge ?? selected?.coverImageMedium;

    return InkWell(
      onTap: onPick,
      borderRadius: AniSurfaceStyle.cardBorderRadiusOf(context),
      child: GlassContainer(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.14),
                borderRadius: AniSurfaceStyle.badgeBorderRadiusOf(context),
              ),
              child: Text(
                slotLabel.toUpperCase(),
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.7,
                  color: accent,
                ),
              ),
            ),
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: AniSurfaceStyle.mediaBorderRadiusOf(context),
              child: SizedBox(
                width: 110,
                height: 152,
                child: cover != null && cover.isNotEmpty
                    ? AniNetworkImage(
                        imageUrl: cover,
                        memCacheWidth: 280,
                        fit: BoxFit.cover,
                        showRetryOnError: false,
                        errorWidget: Container(
                          color: colorScheme.surfaceContainerHigh,
                          child: const Icon(Symbols.movie, size: 32),
                        ),
                      )
                    : Container(
                        color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Symbols.add_circle_outline, size: 32, color: accent),
                            const SizedBox(height: 6),
                            Text(
                              'Pick Anime',
                              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: accent),
                            ),
                          ],
                        ),
                      ),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              selected?.displayTitle ?? 'Tap to choose contender',
              maxLines: 2,
              textAlign: TextAlign.center,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 4),
            Text(
              selected != null
                  ? '${selected.format ?? 'TV'} · ${selected.seasonYear ?? 'TBA'}'
                  : 'Search catalog by title',
              style: theme.textTheme.bodySmall?.copyWith(color: colorScheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}

extension StringFallback on String {
  String ifEmpty(String fallback) => trim().isEmpty ? fallback : this;
}
