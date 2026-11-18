import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/constants/app_breakpoints.dart';
import 'package:anitrack/features/auth/providers/auth_state_provider.dart';
import 'package:anitrack/features/community/models/tier_list_model.dart';
import 'package:anitrack/features/community/providers/tier_list_provider.dart';
import 'package:anitrack/features/discover/providers/discover_providers.dart';
import 'package:anitrack/features/watchlist/providers/watchlist_provider.dart';
import 'package:anitrack/shared/design_system/design_system.dart';
import 'package:anitrack/shared/models/anime_model.dart';

class TierListStudioScreen extends ConsumerStatefulWidget {
  const TierListStudioScreen({super.key});

  @override
  ConsumerState<TierListStudioScreen> createState() => _TierListStudioScreenState();
}

class _TierListStudioScreenState extends ConsumerState<TierListStudioScreen> {
  final GlobalKey _repaintKey = GlobalKey();
  final TextEditingController _titleCtrl = TextEditingController(text: 'Anime Tier List');

  List<TierRowModel> _rows = [
    const TierRowModel(tier: 'S', color: Color(0xFFFF3366), animes: []),
    const TierRowModel(tier: 'A', color: Color(0xFFFF7A00), animes: []),
    const TierRowModel(tier: 'B', color: Color(0xFFFFB800), animes: []),
    const TierRowModel(tier: 'C', color: Color(0xFF00C853), animes: []),
    const TierRowModel(tier: 'D', color: Color(0xFF7C4DFF), animes: []),
  ];

  final List<AnimeModel> _unranked = [];
  bool _initializedSeeds = false;

  @override
  void dispose() {
    _titleCtrl.dispose();
    super.dispose();
  }

  void _initSeeds(List<AnimeModel> candidates) {
    if (_initializedSeeds || candidates.isEmpty) return;
    _initializedSeeds = true;
    setState(() {
      _unranked.addAll(candidates.take(15));
    });
  }

  void _moveToTier(AnimeModel anime, int targetTierIndex) {
    setState(() {
      // Remove from unranked
      _unranked.removeWhere((a) => a.id == anime.id);

      // Remove from any current tier
      for (int i = 0; i < _rows.length; i++) {
        final nextList = List<AnimeModel>.from(_rows[i].animes)
          ..removeWhere((a) => a.id == anime.id);
        _rows[i] = _rows[i].copyWith(animes: nextList);
      }

      // Add to target tier
      final target = List<AnimeModel>.from(_rows[targetTierIndex].animes)..add(anime);
      _rows[targetTierIndex] = _rows[targetTierIndex].copyWith(animes: target);
    });
  }

  void _removeFromTier(AnimeModel anime) {
    setState(() {
      for (int i = 0; i < _rows.length; i++) {
        final nextList = List<AnimeModel>.from(_rows[i].animes)
          ..removeWhere((a) => a.id == anime.id);
        _rows[i] = _rows[i].copyWith(animes: nextList);
      }
      if (!_unranked.any((a) => a.id == anime.id)) {
        _unranked.add(anime);
      }
    });
  }

  void _showTierPicker(AnimeModel anime) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Assign "${anime.displayTitle}" to Tier:',
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: List.generate(_rows.length, (idx) {
                final r = _rows[idx];
                return InkWell(
                  onTap: () {
                    Navigator.of(ctx).pop();
                    _moveToTier(anime, idx);
                  },
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    width: 52,
                    height: 52,
                    decoration: BoxDecoration(
                      color: r.color,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      r.tier,
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w900,
                        color: Colors.white,
                      ),
                    ),
                  ),
                );
              }),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _exportAndShare() async {
    final title = _titleCtrl.text.trim();
    final user = ref.read(currentUserProvider)?.username ?? 'Otaku';

    final textSummary = StringBuffer('$title by @$user\n\n');
    for (final r in _rows) {
      if (r.animes.isNotEmpty) {
        textSummary.writeln('[${r.tier} Tier]: ${r.animes.map((a) => a.displayTitle).join(", ")}');
      }
    }
    textSummary.writeln('\nRanked with AniTrack Tier List Studio');

    await Clipboard.setData(ClipboardData(text: textSummary.toString()));
    if (!mounted) return;
    AniToast.success(context, 'Tier list text card copied to clipboard!');

    // Also offer to publish
    final ok = await ref.read(tierListActionsProvider.notifier).publishTierList(
          title: title,
          rows: _rows,
        );
    if (ok && mounted) {
      AniToast.success(context, 'Published to Community Tier Lists!');
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    // Load available candidates from watchlist and trending
    final watchlistState = ref.watch(watchlistProvider);
    final bundleState = ref.watch(discoverBundleProvider);

    final List<AnimeModel> candidates = [];
    if (watchlistState is WatchlistLoaded) {
      candidates.addAll(watchlistState.data.items.map((w) => w.anime));
    }
    bundleState.whenData((bundle) {
      for (final a in bundle.trending) {
        if (!candidates.any((c) => c.id == a.id)) candidates.add(a);
      }
    });

    if (!_initializedSeeds && candidates.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _initSeeds(candidates));
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Tier List Studio'),
        actions: [
          IconButton(
            tooltip: 'Reset Tiers',
            icon: const Icon(Symbols.restart_alt),
            onPressed: () {
              setState(() {
                _rows = [
                  const TierRowModel(tier: 'S', color: Color(0xFFFF3366), animes: []),
                  const TierRowModel(tier: 'A', color: Color(0xFFFF7A00), animes: []),
                  const TierRowModel(tier: 'B', color: Color(0xFFFFB800), animes: []),
                  const TierRowModel(tier: 'C', color: Color(0xFF00C853), animes: []),
                  const TierRowModel(tier: 'D', color: Color(0xFF7C4DFF), animes: []),
                ];
                _initializedSeeds = false;
                _unranked.clear();
              });
              _initSeeds(candidates);
            },
          ),
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: AniButton.primary(
              size: AniButtonSize.small,
              label: 'Export & Share',
              icon: Symbols.share,
              onPressed: _exportAndShare,
            ),
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: AppBreakpoints.maxContentWidth),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Title editing bar
                Card(
                  elevation: 0,
                  color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.4),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: BorderSide(color: colorScheme.outlineVariant.withValues(alpha: 0.4)),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    child: TextField(
                      controller: _titleCtrl,
                      decoration: const InputDecoration(
                        border: InputBorder.none,
                        prefixIcon: Icon(Symbols.title, size: 20),
                        hintText: 'Enter tier list title...',
                      ),
                      style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
                const SizedBox(height: 16),

                // RepaintBoundary wrapping the visual tier board
                RepaintBoundary(
                  key: _repaintKey,
                  child: Container(
                    decoration: BoxDecoration(
                      color: colorScheme.surface,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: colorScheme.outlineVariant.withValues(alpha: 0.5)),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      children: List.generate(_rows.length, (index) {
                        final row = _rows[index];
                        final isLast = index == _rows.length - 1;

                        return Container(
                          decoration: BoxDecoration(
                            border: isLast
                                ? null
                                : Border(
                                    bottom: BorderSide(
                                      color: colorScheme.outlineVariant.withValues(alpha: 0.4),
                                    ),
                                  ),
                          ),
                          child: IntrinsicHeight(
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                // Tier letter box
                                Container(
                                  width: 76,
                                  color: row.color,
                                  alignment: Alignment.center,
                                  child: Text(
                                    row.tier,
                                    style: const TextStyle(
                                      fontSize: 28,
                                      fontWeight: FontWeight.w900,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),

                                // Anime items container
                                Expanded(
                                  child: Container(
                                    color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.15),
                                    padding: const EdgeInsets.all(8),
                                    constraints: const BoxConstraints(minHeight: 88),
                                    child: row.animes.isEmpty
                                        ? Center(
                                            child: Text(
                                              'Tap anime below to place in ${row.tier}',
                                              style: TextStyle(
                                                fontSize: 11,
                                                color: colorScheme.onSurfaceVariant.withValues(alpha: 0.5),
                                              ),
                                            ),
                                          )
                                        : Wrap(
                                            spacing: 8,
                                            runSpacing: 8,
                                            children: row.animes.map((anime) {
                                              return InkWell(
                                                onTap: () => _removeFromTier(anime),
                                                borderRadius: BorderRadius.circular(8),
                                                child: Tooltip(
                                                  message: '${anime.displayTitle} (tap to remove)',
                                                  child: ClipRRect(
                                                    borderRadius: BorderRadius.circular(8),
                                                    child: SizedBox(
                                                      width: 60,
                                                      height: 80,
                                                      child: CachedNetworkImage(
                                                        imageUrl: anime.coverImageMedium ?? '',
                                                        fit: BoxFit.cover,
                                                        errorWidget: (_, _, _) => Container(
                                                          color: colorScheme.surfaceContainerHigh,
                                                          child: const Icon(Symbols.movie, size: 20),
                                                        ),
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              );
                                            }).toList(),
                                          ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      }),
                    ),
                  ),
                ),
                const SizedBox(height: 24),

                // Unranked Anime Drawer / Tray
                Text(
                  'Unranked Candidates (${_unranked.length})',
                  style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                Text(
                  'Tap any card to assign it to S, A, B, C, or D tier.',
                  style: theme.textTheme.bodySmall?.copyWith(color: colorScheme.onSurfaceVariant),
                ),
                const SizedBox(height: 12),

                if (_unranked.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 32),
                    child: Center(
                      child: Text(
                        'All candidates placed in tiers! Add more anime to your Watchlist to rank them.',
                        style: TextStyle(color: colorScheme.onSurfaceVariant),
                      ),
                    ),
                  )
                else
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: _unranked.map((anime) {
                      return InkWell(
                        onTap: () => _showTierPicker(anime),
                        borderRadius: BorderRadius.circular(8),
                        child: SizedBox(
                          width: 80,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(8),
                                child: SizedBox(
                                  width: 80,
                                  height: 110,
                                  child: CachedNetworkImage(
                                    imageUrl: anime.coverImageMedium ?? '',
                                    fit: BoxFit.cover,
                                    errorWidget: (_, _, _) => Container(
                                      color: colorScheme.surfaceContainerHigh,
                                      child: const Icon(Symbols.movie),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                anime.displayTitle,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w600),
                              ),
                            ],
                          ),
                        ),
                      );
                    }).toList(),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
