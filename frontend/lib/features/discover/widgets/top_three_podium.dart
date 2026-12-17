import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/providers/dio_provider.dart';
import 'package:anitrack/core/services/data_cache_service.dart';
import 'package:anitrack/core/router/routes.dart';
import 'package:anitrack/core/theme/app_theme.dart';
import 'package:anitrack/core/utils/platform_guard.dart';
import 'package:anitrack/features/discover/providers/discover_providers.dart';
import 'package:anitrack/shared/design_system/ani_chip.dart';
import 'package:anitrack/shared/models/anime_model.dart';
import 'package:anitrack/shared/widgets/ani_network_image.dart';
import 'package:anitrack/shared/widgets/error_state.dart';
import 'package:anitrack/shared/widgets/glass_container.dart';
import 'package:anitrack/shared/widgets/loading_shimmer.dart';
import 'package:anitrack/shared/widgets/score_badge.dart';

final selectedYearEraProvider = StateProvider<String>((ref) => '2026');

final topByYearProvider =
    FutureProvider.autoDispose.family<List<AnimeModel>, String>((ref, era) async {
  if (era == '2026') {
    try {
      final bundle = await ref.watch(discoverBundleProvider.future);
      if (bundle.podium2026.isNotEmpty) {
        return bundle.podium2026;
      }
    } catch (_) {
      // Fall back to direct endpoint if bundle fails or lacks podium data.
    }
  }

  final dio = ref.watch(dioProvider);
  final cache = ref.watch(dataCacheServiceProvider);

  return cache.fetchWithTimestampCache<List<AnimeModel>>(
    domain: CacheDomain.catalog,
    key: 'podium_$era',
    networkFetch: () async {
      final res =
          await dio.get('/anime/top-by-year', queryParameters: {'year': era});
      final data = res.data;
      if (data is! Map) throw const FormatException('Unexpected response format');
      return (data['podium'] as List<dynamic>?) ?? [];
    },
    parser: (raw) => (raw as List<dynamic>)
        .map((e) => AnimeModel.fromJson(e as Map<String, dynamic>))
        .toList(),
    isValidCache: (items) => items.isNotEmpty,
    shouldCacheNetworkJson: (raw) => raw is List && raw.isNotEmpty,
  );
});

class TopThreePodium extends ConsumerWidget {
  const TopThreePodium({super.key});

  static const _eras = [
    '2026',
    '2025',
    '2024',
    '2023',
    '2022',
    '2021',
    '2020',
    '2010s',
    'Classics'
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final selectedEra = ref.watch(selectedYearEraProvider);
    final podiumAsync = ref.watch(topByYearProvider(selectedEra));

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: GlassContainer(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        enableBlur: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: isDark
                          ? [
                              const Color(0xFFFBBF24).withValues(alpha: 0.25),
                              const Color(0xFFF59E0B).withValues(alpha: 0.10),
                            ]
                          : [
                              const Color(0xFFFEF3C7),
                              const Color(0xFFFDE68A).withValues(alpha: 0.65),
                            ],
                    ),
                    borderRadius: AniSurfaceStyle.mediaBorderRadiusOf(context, compact: true),
                    border: Border.all(
                      color: isDark
                          ? const Color(0xFFFBBF24).withValues(alpha: 0.4)
                          : const Color(0xFFF59E0B).withValues(alpha: 0.4),
                    ),
                  ),
                  child: Icon(
                    Symbols.emoji_events,
                    color: isDark
                        ? const Color(0xFFFBBF24)
                        : const Color(0xFFB45309),
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            'Hall of Fame',
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: colorScheme.primary.withValues(alpha: 0.12),
                              borderRadius: AniSurfaceStyle.badgeBorderRadiusOf(context),
                            ),
                            child: Text(
                              selectedEra == 'Classics'
                                  ? 'Classics (<2010)'
                                  : '$selectedEra Top 3',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: colorScheme.primary,
                                fontWeight: FontWeight.bold,
                                fontSize: 10,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Highest-rated masterworks across modern seasons and legendary eras',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                          fontSize: 11.5,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),

            // Era Selector Pills with Desktop Keyboard Arrow Traversal (UI-DEF-01)
            Focus(
              onKeyEvent: (node, event) {
                if (event is KeyDownEvent) {
                  final currentIndex = _eras.indexOf(selectedEra);
                  if (event.logicalKey == LogicalKeyboardKey.arrowRight) {
                    if (currentIndex < _eras.length - 1) {
                      ref.read(selectedYearEraProvider.notifier).state =
                          _eras[currentIndex + 1];
                      return KeyEventResult.handled;
                    }
                  } else if (event.logicalKey == LogicalKeyboardKey.arrowLeft) {
                    if (currentIndex > 0) {
                      ref.read(selectedYearEraProvider.notifier).state =
                          _eras[currentIndex - 1];
                      return KeyEventResult.handled;
                    }
                  }
                }
                return KeyEventResult.ignored;
              },
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: _eras.map((era) {
                    final isSel = era == selectedEra;
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: AniFilterChip(
                        label: era == 'Classics' ? 'Classics (<2010)' : era,
                        isSelected: isSel,
                        height: 30,
                        onSelected: (val) {
                          if (val) {
                            ref.read(selectedYearEraProvider.notifier).state =
                                era;
                          }
                        },
                      ),
                    );
                  }).toList(),
                ),
              ),
            ),
            const SizedBox(height: 12),

            // Podium Display with smooth Era Switch transition
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 280),
              switchInCurve: Curves.easeOutCubic,
              switchOutCurve: Curves.easeIn,
              child: KeyedSubtree(
                key: ValueKey(selectedEra),
                child: podiumAsync.when(
                  data: (podium) {
                    if (podium.isEmpty) {
                      return Container(
                        height: 160,
                        alignment: Alignment.center,
                        child: Text(
                          'No podium entries found for $selectedEra',
                          style: TextStyle(
                            color: colorScheme.onSurfaceVariant,
                            fontSize: 12.5,
                          ),
                        ),
                      );
                    }

                    final first = podium.isNotEmpty ? podium[0] : null;
                    final second = podium.length > 1 ? podium[1] : null;
                    final third = podium.length > 2 ? podium[2] : null;

                    return LayoutBuilder(
                      builder: (context, constraints) {
                        final w = constraints.maxWidth;
                        final isWide = w >= 820;
                        final gap = isWide ? 14.0 : (w >= 520 ? 12.0 : 8.0);
                        final sideHeight = isWide ? 174.0 : (w >= 520 ? 200.0 : 184.0);
                        final topHeight = isWide ? 198.0 : (w >= 520 ? 216.0 : 198.0);

                        // Horizontal 3-column podium (#2 - #1 - #3) on every screen size
                        return Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            if (second != null)
                              Expanded(
                                flex: 10,
                                child: _PodiumShowcaseCard(
                                  anime: second,
                                  era: selectedEra,
                                  rank: 2,
                                  height: sideHeight,
                                ),
                              )
                            else
                              const Spacer(flex: 10),
                            SizedBox(width: gap),
                            if (first != null)
                              Expanded(
                                flex: 11,
                                child: _PodiumShowcaseCard(
                                  anime: first,
                                  era: selectedEra,
                                  rank: 1,
                                  height: topHeight,
                                ),
                              )
                            else
                              const Spacer(flex: 11),
                            SizedBox(width: gap),
                            if (third != null)
                              Expanded(
                                flex: 10,
                                child: _PodiumShowcaseCard(
                                  anime: third,
                                  era: selectedEra,
                                  rank: 3,
                                  height: sideHeight - 4,
                                ),
                              )
                            else
                              const Spacer(flex: 10),
                          ],
                        );
                      },
                    );
                  },
                  loading: () => _buildLoadingSkeleton(),
                  error: (err, _) => ErrorStateWidget.fromError(
                    error: err,
                    subject: 'Hall of Fame',
                    compact: true,
                    onRetry: () => ref.invalidate(topByYearProvider(selectedEra)),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLoadingSkeleton() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 820;
        final gap = isWide ? 14.0 : 8.0;
        return Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              flex: 10,
              child: ShimmerBox(
                width: double.infinity,
                height: isWide ? 176 : 180,
                borderRadius: AniSurfaceStyle.panelBorderRadiusOf(context),
              ),
            ),
            SizedBox(width: gap),
            Expanded(
              flex: 11,
              child: ShimmerBox(
                width: double.infinity,
                height: isWide ? 198 : 196,
                borderRadius: AniSurfaceStyle.panelBorderRadiusOf(context),
              ),
            ),
            SizedBox(width: gap),
            Expanded(
              flex: 10,
              child: ShimmerBox(
                width: double.infinity,
                height: isWide ? 170 : 176,
                borderRadius: AniSurfaceStyle.panelBorderRadiusOf(context),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _RankVisualTokens {
  final String label;
  final IconData icon;
  final Color badgeBg;
  final Color badgeFg;
  final Color borderColor;
  final Color accentColor;

  const _RankVisualTokens({
    required this.label,
    required this.icon,
    required this.badgeBg,
    required this.badgeFg,
    required this.borderColor,
    required this.accentColor,
  });

  factory _RankVisualTokens.forRank(int rank, {required bool isDark}) {
    return switch (rank) {
      1 => _RankVisualTokens(
          label: '#1 CHAMPION',
          icon: Symbols.emoji_events,
          badgeBg: isDark
              ? const Color(0xFFFBBF24).withValues(alpha: 0.18)
              : const Color(0xFFFEF3C7),
          badgeFg:
              isDark ? const Color(0xFFFDE68A) : const Color(0xFFB45309),
          borderColor: isDark
              ? const Color(0xFFFBBF24).withValues(alpha: 0.55)
              : const Color(0xFFF59E0B).withValues(alpha: 0.65),
          accentColor:
              isDark ? const Color(0xFFFBBF24) : const Color(0xFFD97706),
        ),
      2 => _RankVisualTokens(
          label: '#2 SILVER',
          icon: Symbols.military_tech,
          badgeBg: isDark
              ? const Color(0xFF94A3B8).withValues(alpha: 0.18)
              : const Color(0xFFF1F5F9),
          badgeFg:
              isDark ? const Color(0xFFE2E8F0) : const Color(0xFF334155),
          borderColor: isDark
              ? const Color(0xFF94A3B8).withValues(alpha: 0.40)
              : const Color(0xFFCBD5E1),
          accentColor:
              isDark ? const Color(0xFFCBD5E1) : const Color(0xFF64748B),
        ),
      _ => _RankVisualTokens(
          label: '#3 BRONZE',
          icon: Symbols.workspace_premium,
          badgeBg: isDark
              ? const Color(0xFFFB923C).withValues(alpha: 0.18)
              : const Color(0xFFFFEDD5),
          badgeFg:
              isDark ? const Color(0xFFFED7AA) : const Color(0xFF9A3412),
          borderColor: isDark
              ? const Color(0xFFFB923C).withValues(alpha: 0.42)
              : const Color(0xFFFB923C).withValues(alpha: 0.60),
          accentColor:
              isDark ? const Color(0xFFFB923C) : const Color(0xFFEA580C),
        ),
    };
  }
}

class _PodiumShowcaseCard extends StatefulWidget {
  final AnimeModel anime;
  final String era;
  final int rank;
  final double height;

  const _PodiumShowcaseCard({
    required this.anime,
    required this.era,
    required this.rank,
    required this.height,
  });

  @override
  State<_PodiumShowcaseCard> createState() => _PodiumShowcaseCardState();
}

class _PodiumShowcaseCardState extends State<_PodiumShowcaseCard> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final tokens = _RankVisualTokens.forRank(widget.rank, isDark: isDark);
    final isChampion = widget.rank == 1;

    final imageUrl =
        widget.anime.coverImageLarge ?? widget.anime.coverImageMedium;
    final backdropUrl = widget.anime.bannerImage ?? imageUrl;
    final heroTag = 'podium_${widget.era}_${widget.rank}_${widget.anime.id}';

    // Metadata specs line: e.g. "TV • 2009 • 64 eps"
    final specs = <String>[
      if (widget.anime.format != null && widget.anime.format!.isNotEmpty)
        widget.anime.format!.replaceAll('_', ' '),
      if (widget.anime.seasonYear != null) '${widget.anime.seasonYear}',
      if (widget.anime.episodes != null) '${widget.anime.episodes} eps',
    ];

    final cardBg = isDark
        ? colorScheme.surfaceContainerHigh
        : Colors.white;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: GestureDetector(
        onTap: () => context.push(
          AppRoutes.animeDetailRoute(widget.anime.id),
          extra: {'anime': widget.anime, 'heroTag': heroTag},
        ),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
          height: widget.height,
          transform: Matrix4.translationValues(0.0, _isHovered ? -4.0 : 0.0, 0.0),
          decoration: BoxDecoration(
            color: cardBg,
            borderRadius: AniSurfaceStyle.panelBorderRadiusOf(context),
            border: Border.all(
              color: _isHovered
                  ? tokens.accentColor
                  : tokens.borderColor,
              width: isChampion ? (_isHovered ? 2.0 : 1.6) : (_isHovered ? 1.5 : 1.0),
            ),
            boxShadow: [
              if (isChampion || _isHovered)
                ...AppShadows.customGlow(
                  context,
                  color: tokens.accentColor,
                  alpha: _isHovered
                      ? (isDark ? 0.28 : 0.22)
                      : (isDark ? 0.16 : 0.12),
                  blurRadius: _isHovered ? 20 : 14,
                  offset: const Offset(0, 6),
                )
              else if (!PlatformGuard.useLightweightShadows)
                ...AppShadows.elevation1(context),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(
              AniSurfaceStyle.innerRadius(AniSurfaceStyle.panelRadiusOf(context)),
            ),
            child: Stack(
              fit: StackFit.expand,
              children: [
                // 1. Low-resolution Tinted Art Backdrop (naturally soft upscaling without ImageFiltered blur)
                if (backdropUrl != null && backdropUrl.isNotEmpty)
                  RepaintBoundary(
                    child: AniNetworkImage(
                      imageUrl: backdropUrl,
                      memCacheWidth: 96,
                      fit: BoxFit.cover,
                      showRetryOnError: false,
                      errorWidget: const SizedBox.shrink(),
                    ),
                  ),

                // 2. Surface Readability Scrim & Metallic Corner Tint
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: isDark
                          ? [
                              tokens.accentColor.withValues(alpha: 0.10),
                              colorScheme.surfaceContainer.withValues(alpha: 0.88),
                              colorScheme.surfaceContainerLowest.withValues(alpha: 0.94),
                            ]
                          : [
                              tokens.accentColor.withValues(alpha: 0.06),
                              colorScheme.surfaceContainer.withValues(alpha: 0.88),
                              colorScheme.surfaceContainer.withValues(alpha: 0.96),
                            ],
                    ),
                  ),
                ),

                // 3. Foreground Content: Vertical compact podium card on < 220px slot, rich horizontal split on wider cards
                LayoutBuilder(
                  builder: (context, slot) {
                    final posterWidget = Hero(
                      tag: heroTag,
                      child: imageUrl != null && imageUrl.isNotEmpty
                          ? AniNetworkImage(
                              imageUrl: imageUrl,
                              memCacheWidth: 280,
                              fit: BoxFit.cover,
                              showRetryOnError: false,
                              placeholder: _PosterFallback(
                                title: widget.anime.displayTitle,
                                accent: tokens.accentColor,
                                isDark: isDark,
                              ),
                              errorWidget: _PosterFallback(
                                title: widget.anime.displayTitle,
                                accent: tokens.accentColor,
                                isDark: isDark,
                              ),
                            )
                          : _PosterFallback(
                              title: widget.anime.displayTitle,
                              accent: tokens.accentColor,
                              isDark: isDark,
                            ),
                    );

                    if (slot.maxWidth < 220) {
                      return Padding(
                        padding: const EdgeInsets.all(7),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(
                              child: ClipRRect(
                                borderRadius: AniSurfaceStyle.mediaBorderRadiusOf(
                                  context,
                                  compact: true,
                                ),
                                child: Stack(
                                  fit: StackFit.expand,
                                  children: [
                                    posterWidget,
                                    Positioned(
                                      top: 4,
                                      left: 4,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: tokens.badgeBg.withValues(alpha: 0.94),
                                          borderRadius: AniSurfaceStyle.badgeBorderRadiusOf(context),
                                          border: Border.all(
                                            color: tokens.borderColor.withValues(alpha: 0.8),
                                          ),
                                        ),
                                        child: Text(
                                          '#${widget.rank}',
                                          style: TextStyle(
                                            fontSize: 9.5,
                                            fontWeight: FontWeight.w900,
                                            color: tokens.badgeFg,
                                          ),
                                        ),
                                      ),
                                    ),
                                    if (widget.anime.avgScore != null)
                                      Positioned(
                                        bottom: 4,
                                        right: 4,
                                        child: ScoreBadge(
                                          score: widget.anime.avgScore,
                                          size: 22,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(height: 5),
                            Text(
                              widget.anime.displayTitle,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.labelMedium?.copyWith(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w800,
                                height: 1.12,
                              ),
                            ),
                            if (widget.anime.seasonYear != null || specs.isNotEmpty) ...[
                              const SizedBox(height: 1),
                              Text(
                                '${widget.anime.seasonYear ?? specs.first}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: colorScheme.onSurfaceVariant,
                                  fontSize: 9.0,
                                ),
                              ),
                            ],
                          ],
                        ),
                      );
                    }

                    return Padding(
                      padding: EdgeInsets.fromLTRB(
                        isChampion ? 14 : 12,
                        isChampion ? 14 : 12,
                        isChampion ? 14 : 12,
                        isChampion ? 15 : 13,
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // True 2:3 Portrait Poster
                          AspectRatio(
                            aspectRatio: 2 / 3,
                            child: Container(
                              decoration: BoxDecoration(
                                borderRadius: AniSurfaceStyle.mediaBorderRadiusOf(context, compact: true),
                                border: Border.all(
                                  color: tokens.borderColor.withValues(alpha: 0.8),
                                  width: isChampion ? 1.5 : 1.0,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(
                                      alpha: isDark ? 0.45 : 0.14,
                                    ),
                                    blurRadius: 10,
                                    offset: const Offset(0, 4),
                                  ),
                                ],
                              ),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(
                                  AniSurfaceStyle.innerRadius(
                                    AniSurfaceStyle.mediaRadiusOf(
                                      context,
                                      compact: true,
                                    ),
                                  ),
                                ),
                                child: posterWidget,
                              ),
                            ),
                          ),
                          const SizedBox(width: 14),

                          // Right Info Column
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                // Top Row: Rank Badge + Score Circle
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  crossAxisAlignment: CrossAxisAlignment.center,
                                  children: [
                                    Flexible(
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 3.5,
                                        ),
                                        decoration: BoxDecoration(
                                          color: tokens.badgeBg,
                                          borderRadius: AniSurfaceStyle.badgeBorderRadiusOf(context),
                                          border: Border.all(
                                            color: tokens.borderColor.withValues(alpha: 0.7),
                                          ),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(
                                              tokens.icon,
                                              size: 13,
                                              color: tokens.badgeFg,
                                            ),
                                            const SizedBox(width: 4),
                                            Flexible(
                                              child: Text(
                                                tokens.label,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  fontSize: 10,
                                                  fontWeight: FontWeight.w800,
                                                  letterSpacing: 0.3,
                                                  color: tokens.badgeFg,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                    if (widget.anime.avgScore != null) ...[
                                      const SizedBox(width: 6),
                                      ScoreBadge(
                                        score: widget.anime.avgScore,
                                        size: isChampion ? 30 : 26,
                                      ),
                                    ],
                                  ],
                                ),
                                SizedBox(height: isChampion ? 8 : 6),

                                // Anime Title
                                Text(
                                  widget.anime.displayTitle,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontSize: isChampion ? 14.5 : 13,
                                    fontWeight: FontWeight.w800,
                                    height: 1.22,
                                  ),
                                ),

                                if (specs.isNotEmpty) ...[
                                  const SizedBox(height: 4),
                                  Text(
                                    specs.join(' • '),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: colorScheme.onSurfaceVariant,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ],

                            const Spacer(),

                            // Bottom Row: Single-line Mini Genre Pills + Interactive Explore Cue
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                Expanded(
                                  child: SingleChildScrollView(
                                    scrollDirection: Axis.horizontal,
                                    physics: const NeverScrollableScrollPhysics(),
                                    child: Row(
                                      children: widget.anime.genres
                                          .take(2)
                                          .map((g) => Padding(
                                                padding: const EdgeInsets.only(right: 5),
                                                child: Container(
                                                  padding: const EdgeInsets.symmetric(
                                                    horizontal: 7,
                                                    vertical: 2.5,
                                                  ),
                                                  decoration: BoxDecoration(
                                                    color: isDark
                                                        ? Colors.white.withValues(alpha: 0.08)
                                                        : const Color(0xFFF1F5F9),
                                                    borderRadius:
                                                        AniSurfaceStyle.badgeBorderRadiusOf(context),
                                                    border: Border.all(
                                                      color: isDark
                                                          ? Colors.white.withValues(alpha: 0.10)
                                                          : const Color(0xFFE2E8F0),
                                                    ),
                                                  ),
                                                  child: Text(
                                                    g,
                                                    maxLines: 1,
                                                    overflow: TextOverflow.ellipsis,
                                                    style: TextStyle(
                                                      fontSize: 10,
                                                      fontWeight: FontWeight.w600,
                                                      color: isDark
                                                          ? colorScheme.onSurfaceVariant
                                                          : const Color(0xFF475569),
                                                    ),
                                                  ),
                                                ),
                                              ))
                                          .toList(),
                                    ),
                                  ),
                                ),
                                AnimatedOpacity(
                                  duration: const Duration(milliseconds: 160),
                                  opacity: _isHovered ? 1.0 : 0.45,
                                  child: Padding(
                                    padding: const EdgeInsets.only(left: 6),
                                    child: Icon(
                                      Symbols.arrow_forward,
                                      size: 15,
                                      color: _isHovered
                                          ? tokens.accentColor
                                          : colorScheme.onSurfaceVariant,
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
                );
              },
            ),

                // 4. Bottom Metallic Pedestal Accent Strip
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: Container(
                    height: isChampion ? 3.5 : 2.5,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          tokens.accentColor.withValues(alpha: 0.25),
                          tokens.accentColor,
                          tokens.accentColor.withValues(alpha: 0.25),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PosterFallback extends StatelessWidget {
  final String title;
  final Color accent;
  final bool isDark;

  const _PosterFallback({
    required this.title,
    required this.accent,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    final initial = title.trim().isNotEmpty ? title.trim()[0].toUpperCase() : '?';
    final fallbackBg = Theme.of(context).colorScheme.surfaceContainerHighest;

    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: isDark
              ? [
                  accent.withValues(alpha: 0.25),
                  fallbackBg,
                ]
              : [
                  accent.withValues(alpha: 0.16),
                  fallbackBg,
                ],
        ),
      ),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Symbols.movie,
              size: 22,
              color: accent.withValues(alpha: 0.8),
            ),
            const SizedBox(height: 4),
            Text(
              initial,
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                color: accent.withValues(alpha: 0.9),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
