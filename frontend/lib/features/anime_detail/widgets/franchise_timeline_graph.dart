import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/constants/app_breakpoints.dart';
import 'package:anitrack/core/router/guarded_navigation.dart';
import 'package:anitrack/core/theme/app_colors.dart';
import 'package:anitrack/core/utils/external_url_launcher.dart';
import 'package:anitrack/features/anime_detail/models/anime_detail_model.dart';
import 'package:anitrack/features/watchlist/models/watchlist_model.dart';
import 'package:anitrack/features/watchlist/providers/watchlist_provider.dart';
import 'package:anitrack/shared/design_system/in_app_notification.dart';
import 'package:anitrack/shared/widgets/glass_container.dart';

enum FranchiseOrderMode { release, story, canon }

class _TimelineNode {
  final int? animeId;
  final String title;
  final String relationLabel;
  final String? format;
  final int? year;
  final int? episodes;
  final double? avgScore;
  final String? coverImage;
  final int? anilistId;
  final int? malId;
  final String? externalUrl;
  final bool isMangaOrNovel;
  final bool isCurrent;
  final bool isCanonCore;
  final int storyOrderWeight;

  const _TimelineNode({
    this.animeId,
    required this.title,
    required this.relationLabel,
    this.format,
    this.year,
    this.episodes,
    this.avgScore,
    this.coverImage,
    this.anilistId,
    this.malId,
    this.externalUrl,
    this.isMangaOrNovel = false,
    this.isCurrent = false,
    this.isCanonCore = true,
    this.storyOrderWeight = 0,
  });
}

/// Interactive Franchise Timeline & Watch Order Navigator.
/// Displays connected bezier nodes with Release, Story, and Canon-only modes
/// plus live watchlist completion indicators.
class FranchiseTimelineGraph extends ConsumerStatefulWidget {
  final AnimeDetailModel anime;
  final WatchlistEntryModel? currentWatchlistEntry;

  const FranchiseTimelineGraph({
    super.key,
    required this.anime,
    this.currentWatchlistEntry,
  });

  @override
  ConsumerState<FranchiseTimelineGraph> createState() => _FranchiseTimelineGraphState();
}

class _FranchiseTimelineGraphState extends ConsumerState<FranchiseTimelineGraph> {
  FranchiseOrderMode _mode = FranchiseOrderMode.story;

  int _weightForRelation(String relation) {
    final upper = relation.toUpperCase();
    if (upper.contains('PREQUEL')) return -2;
    if (upper.contains('PARENT')) return -1;
    if (upper.contains('SEQUEL')) return 2;
    if (upper.contains('SIDE') || upper.contains('SPIN')) return 1;
    if (upper.contains('SUMMARY') || upper.contains('COMPILATION')) return 3;
    return 4;
  }

  bool _isCanonRelation(String relation) {
    final upper = relation.toUpperCase();
    return upper.contains('PREQUEL') ||
        upper.contains('SEQUEL') ||
        upper.contains('PARENT') ||
        upper.contains('MAIN');
  }

  List<_TimelineNode> _buildNodes() {
    final anime = widget.anime;
    final currentNode = _TimelineNode(
      animeId: anime.id,
      title: anime.displayTitle,
      relationLabel: 'CURRENT',
      format: anime.format,
      year: anime.seasonYear,
      episodes: anime.episodes,
      avgScore: anime.avgScore,
      coverImage: anime.coverImageMedium ?? anime.coverImageLarge,
      anilistId: anime.anilistId ?? anime.id,
      isCurrent: true,
      isCanonCore: true,
      storyOrderWeight: 0,
    );

    final relNodes = anime.relations.map((rel) {
      final isSourcePrint = rel.isMangaOrNovel;
      return _TimelineNode(
        animeId: isSourcePrint ? null : rel.animeId,
        title: rel.title,
        relationLabel: isSourcePrint
            ? 'SOURCE (${rel.relation.toUpperCase()})'
            : rel.relation.toUpperCase(),
        format: rel.type ?? rel.mediaType,
        year: rel.seasonYear,
        episodes: rel.episodes,
        avgScore: rel.avgScore,
        coverImage: rel.coverImage,
        anilistId: rel.anilistId,
        malId: rel.malId,
        externalUrl: rel.url,
        isMangaOrNovel: isSourcePrint,
        isCurrent: false,
        isCanonCore: rel.isCanon ?? _isCanonRelation(rel.relation),
        storyOrderWeight: rel.storyOrderWeight ?? _weightForRelation(rel.relation),
      );
    }).toList();

    List<_TimelineNode> combined = [
      currentNode,
      ...(_mode == FranchiseOrderMode.canon
          ? relNodes.where((n) => n.isCanonCore)
          : relNodes),
    ];

    if (_mode == FranchiseOrderMode.release) {
      combined.sort((a, b) {
        final yA = a.year ?? 9999;
        final yB = b.year ?? 9999;
        if (yA != yB) return yA.compareTo(yB);
        return a.storyOrderWeight.compareTo(b.storyOrderWeight);
      });
    } else {
      combined.sort((a, b) {
        if (a.storyOrderWeight != b.storyOrderWeight) {
          return a.storyOrderWeight.compareTo(b.storyOrderWeight);
        }
        return (a.year ?? 9999).compareTo(b.year ?? 9999);
      });
    }

    return combined;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final anime = widget.anime;

    if (anime.relations.isEmpty) {
      return const SizedBox.shrink();
    }

    final watchlistState = ref.watch(watchlistProvider);
    final watchlistItems = watchlistState is WatchlistLoaded
        ? watchlistState.data.items
        : <WatchlistEntryModel>[];

    final nodes = _buildNodes();
    final sequelNodes = nodes.where((n) => n.relationLabel.contains('SEQUEL')).toList();
    final nextSequel = sequelNodes.isNotEmpty ? sequelNodes.first : null;
    final isNearEndOrDone = widget.currentWatchlistEntry != null &&
        (widget.currentWatchlistEntry!.status == 'COMPLETED' ||
            (anime.episodes != null &&
                anime.episodes! > 0 &&
                widget.currentWatchlistEntry!.progress >= anime.episodes! - 1));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Header + Order Mode Switcher
        Row(
          children: [
            Icon(Symbols.timeline, size: 20, color: colorScheme.primary),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Franchise Watch Order (${anime.relations.length})',
                style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),

        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: _ModeButton(
                icon: Symbols.auto_stories,
                label: 'Story Order',
                selected: _mode == FranchiseOrderMode.story,
                onTap: () => setState(() => _mode = FranchiseOrderMode.story),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _ModeButton(
                icon: Symbols.calendar_today,
                label: 'Release Order',
                selected: _mode == FranchiseOrderMode.release,
                onTap: () => setState(() => _mode = FranchiseOrderMode.release),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _ModeButton(
                icon: Symbols.verified,
                label: 'Canon Only',
                selected: _mode == FranchiseOrderMode.canon,
                onTap: () => setState(() => _mode = FranchiseOrderMode.canon),
              ),
            ),
          ],
        ),

        const SizedBox(height: 12),

        // Next in Franchise Auto-Suggestion Banner
        if (nextSequel != null && isNearEndOrDone) ...[
          GlassContainer(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            enableBlur: false,
            customBorder: Border.all(color: colorScheme.primary.withValues(alpha: 0.45)),
            child: InkWell(
              onTap: () => _openNode(context, nextSequel),
              child: Row(
                children: [
                  Icon(Symbols.arrow_forward, size: 18, color: colorScheme.primary),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'UP NEXT IN FRANCHISE',
                          style: TextStyle(
                            fontSize: 9.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.8,
                            color: colorScheme.primary,
                          ),
                        ),
                        Text(
                          nextSequel.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: colorScheme.primary.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      'Open Sequel',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: colorScheme.primary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
        ],

        // Horizontal Connected Node Graph
        LayoutBuilder(
          builder: (context, constraints) {
            final isNarrow = constraints.maxWidth < AppBreakpoints.mobile;
            final connectorW = isNarrow ? 16.0 : 34.0;
            final nodeW = isNarrow
                ? ((constraints.maxWidth - (connectorW * 2)) / 3.15).clamp(78.0, 108.0)
                : 210.0;
            return SizedBox(
              height: isNarrow ? 148 : 158,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: nodes.length,
                separatorBuilder: (_, index) => SizedBox(
                  width: connectorW,
                  child: CustomPaint(
                    painter: _BezierConnectorPainter(
                      color: colorScheme.primary.withValues(alpha: 0.55),
                    ),
                  ),
                ),
                itemBuilder: (context, index) {
                  final node = nodes[index];
                  final WatchlistEntryModel? matchEntry = _findWatchlistMatch(watchlistItems, node);

                  return _FranchiseNodeCard(
                    node: node,
                    cardWidth: nodeW,
                    watchlistEntry: matchEntry,
                    onTap: () => _openNode(context, node),
                  );
                },
              ),
            );
          },
        ),
      ],
    );
  }

  WatchlistEntryModel? _findWatchlistMatch(
    List<WatchlistEntryModel> items,
    _TimelineNode node,
  ) {
    if (node.isCurrent) return widget.currentWatchlistEntry;
    for (final item in items) {
      if (node.animeId != null && item.anime.id == node.animeId) {
        return item;
      }
      if (node.anilistId != null && item.anime.anilistId == node.anilistId) {
        return item;
      }
      if (item.anime.displayTitle.toLowerCase() == node.title.toLowerCase()) {
        return item;
      }
    }
    return null;
  }

  bool _isResolvingNode = false;

  Future<void> _openNode(BuildContext context, _TimelineNode node) async {
    if (node.isCurrent || _isResolvingNode) return;
    if (node.isMangaOrNovel) {
      final targetUrl = node.externalUrl ??
          (node.anilistId != null
              ? 'https://anilist.co/manga/${node.anilistId}'
              : null);
      if (targetUrl != null && targetUrl.isNotEmpty) {
        await safeLaunchExternalUrl(targetUrl, context: context);
      } else if (context.mounted) {
        InAppNotification.info(
          context,
          'Source reference "${node.title}" has no external link available.',
        );
      }
      return;
    }
    if (node.animeId != null && node.animeId! > 0) {
      await GuardedNavigation.openAnimeDetail(
        context,
        ref,
        animeId: node.animeId!,
      );
      return;
    }

    setState(() => _isResolvingNode = true);
    try {
      final opened = await GuardedNavigation.resolveAndOpenAnimeDetail(
        context,
        ref,
        anilistId: node.anilistId,
        malId: node.malId,
        title: node.title,
      );
      if (!opened && context.mounted) {
        InAppNotification.warning(
          context,
          '"${node.title}" is not yet available in the catalog.',
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isResolvingNode = false);
      }
    }
  }
}

class _ModeButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _ModeButton({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: selected
              ? colorScheme.primary.withValues(alpha: 0.16)
              : AppSurfaces.panelFill(context),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: selected
                ? colorScheme.primary.withValues(alpha: 0.55)
                : AppSurfaces.borderColor(context),
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.max,
          children: [
            Icon(
              icon,
              size: 14,
              color: selected ? colorScheme.primary : colorScheme.onSurfaceVariant,
            ),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: selected ? colorScheme.primary : colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FranchiseNodeCard extends StatelessWidget {
  final _TimelineNode node;
  final double cardWidth;
  final WatchlistEntryModel? watchlistEntry;
  final VoidCallback onTap;

  const _FranchiseNodeCard({
    required this.node,
    this.cardWidth = 210,
    this.watchlistEntry,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final isCompleted = watchlistEntry?.status == 'COMPLETED';
    final isWatching = watchlistEntry?.status == 'WATCHING';
    final isCompact = cardWidth < 160;

    final Color borderColor = node.isCurrent
        ? colorScheme.primary
        : isCompleted
            ? AppColors.completed.withValues(alpha: 0.7)
            : isWatching
                ? AppColors.watching.withValues(alpha: 0.7)
                : colorScheme.outlineVariant.withValues(alpha: 0.3);

    return SizedBox(
      width: cardWidth,
      child: GlassContainer(
        padding: EdgeInsets.zero,
        borderRadius: BorderRadius.circular(12),
        enableBlur: false,
        customBorder: Border.all(color: borderColor),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Padding(
            padding: EdgeInsets.all(isCompact ? 7 : 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Top Relation & Watch State Row
                Row(
                  children: [
                    Flexible(
                      child: Container(
                        padding: EdgeInsets.symmetric(
                          horizontal: isCompact ? 4 : 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: node.isCurrent
                              ? colorScheme.primary.withValues(alpha: 0.18)
                              : AppSurfaces.panelFill(context),
                          borderRadius: BorderRadius.circular(5),
                        ),
                        child: Text(
                          node.relationLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: isCompact ? 8 : 9,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.4,
                            color: node.isCurrent ? colorScheme.primary : colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    if (isCompleted)
                      Icon(Symbols.check_circle, size: isCompact ? 13 : 15, color: AppColors.completed, fill: 1)
                    else if (isWatching)
                      Icon(Symbols.play_circle, size: isCompact ? 13 : 15, color: AppColors.watching, fill: 1)
                    else if (!isCompact && node.avgScore != null)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                        decoration: BoxDecoration(
                          color: AppColors.adaptAccent(context, const Color(0xFFFBBF24)).withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(4),
                          border: Border.all(color: AppColors.adaptAccent(context, const Color(0xFFFBBF24)).withValues(alpha: 0.35)),
                        ),
                        child: Text(
                          node.avgScore!.toStringAsFixed(1),
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: AppColors.adaptAccent(context, const Color(0xFFFBBF24)),
                          ),
                        ),
                      ),
                  ],
                ),

                SizedBox(height: isCompact ? 5 : 8),

                // Thumbnail + Title
                if (isCompact) ...[
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(7),
                      child: SizedBox(
                        width: double.infinity,
                        child: node.coverImage != null
                            ? CachedNetworkImage(
                                imageUrl: node.coverImage!,
                                memCacheWidth: 140,
                                fit: BoxFit.cover,
                                errorWidget: (_, _, _) => Container(
                                  color: colorScheme.surfaceContainerHighest,
                                  child: const Icon(Symbols.movie, size: 16),
                                ),
                              )
                            : Container(
                                color: colorScheme.surfaceContainerHighest,
                                child: const Icon(Symbols.movie, size: 16),
                              ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    node.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      fontSize: 10,
                      height: 1.12,
                    ),
                  ),
                ] else
                  Expanded(
                    child: Row(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(7),
                          child: SizedBox(
                            width: 48,
                            height: 68,
                            child: node.coverImage != null
                                ? CachedNetworkImage(
                                    imageUrl: node.coverImage!,
                                    memCacheWidth: 140,
                                    fit: BoxFit.cover,
                                    errorWidget: (_, _, _) => Container(
                                      color: colorScheme.surfaceContainerHighest,
                                      child: const Icon(Symbols.movie, size: 18),
                                    ),
                                  )
                                : Container(
                                    color: colorScheme.surfaceContainerHighest,
                                    child: const Icon(Symbols.movie, size: 18),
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
                                node.title,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 12.5,
                                  height: 1.2,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                [
                                  if (node.format != null) node.format!,
                                  if (node.year != null) '${node.year}',
                                  if (node.episodes != null) '${node.episodes} eps',
                                ].join(' • '),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 10.5, color: colorScheme.onSurfaceVariant),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                // Bottom Status Strip
                if (watchlistEntry != null)
                  Text(
                    isCompleted
                        ? 'Watched all episodes'
                        : 'Progress: Ep ${watchlistEntry!.progress}',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: isCompleted ? AppColors.watching : AppColors.completed,
                    ),
                  )
                else
                  Text(
                    node.isCurrent
                        ? 'Viewing Now'
                        : (node.isMangaOrNovel
                            ? 'Open Source Reference'
                            : 'Tap to explore'),
                    style: TextStyle(
                      fontSize: 10,
                      color: colorScheme.onSurfaceVariant.withValues(alpha: 0.7),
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

class _BezierConnectorPainter extends CustomPainter {
  final Color color;

  const _BezierConnectorPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 2.0
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    final midY = size.height / 2;
    final path = Path()
      ..moveTo(2, midY)
      ..cubicTo(
        size.width * 0.4,
        midY - 12,
        size.width * 0.6,
        midY + 12,
        size.width - 4,
        midY,
      );

    canvas.drawPath(path, paint);

    // Arrowhead
    final arrowPaint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;
    final arrow = Path()
      ..moveTo(size.width - 2, midY)
      ..lineTo(size.width - 9, midY - 4)
      ..lineTo(size.width - 9, midY + 4)
      ..close();
    canvas.drawPath(arrow, arrowPaint);
  }

  @override
  bool shouldRepaint(covariant _BezierConnectorPainter oldDelegate) {
    return oldDelegate.color != color;
  }
}
