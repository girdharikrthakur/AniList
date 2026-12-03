import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/constants/app_breakpoints.dart';
import 'package:anitrack/core/l10n/app_locale.dart';
import 'package:anitrack/core/router/routes.dart';
import 'package:anitrack/features/auth/providers/auth_state_provider.dart';
import 'package:anitrack/features/community/models/tier_list_model.dart';
import 'package:anitrack/features/community/providers/tier_list_provider.dart';
import 'package:anitrack/features/discover/providers/discover_providers.dart';
import 'package:anitrack/features/watchlist/providers/watchlist_provider.dart';
import 'package:anitrack/shared/design_system/design_system.dart';
import 'package:anitrack/shared/models/anime_model.dart';
import 'package:anitrack/shared/widgets/anime_catalog_picker_dialog.dart';
import 'package:anitrack/shared/widgets/glass_container.dart';

class TierListStudioScreen extends ConsumerStatefulWidget {
  const TierListStudioScreen({super.key});

  @override
  ConsumerState<TierListStudioScreen> createState() => _TierListStudioScreenState();
}

class _TierListStudioScreenState extends ConsumerState<TierListStudioScreen> {
  final TextEditingController _titleCtrl = TextEditingController(text: 'Anime Tier List');
  bool _isSaving = false;
  String? _editingTierListId;
  String _visibility = 'private';

  static const Map<String, Color> _tierColors = {
    'S': Color(0xFFFF3366),
    'A': Color(0xFFFF7A00),
    'B': Color(0xFFFFB800),
    'C': Color(0xFF00C853),
    'D': Color(0xFF7C4DFF),
  };

  List<TierRowModel> _defaultEmptyRows() => const [
        TierRowModel(tier: 'S', color: Color(0xFFFF3366), animes: []),
        TierRowModel(tier: 'A', color: Color(0xFFFF7A00), animes: []),
        TierRowModel(tier: 'B', color: Color(0xFFFFB800), animes: []),
        TierRowModel(tier: 'C', color: Color(0xFF00C853), animes: []),
        TierRowModel(tier: 'D', color: Color(0xFF7C4DFF), animes: []),
      ];

  late List<TierRowModel> _rows = _defaultEmptyRows();
  final List<AnimeModel> _unranked = [];

  @override
  void dispose() {
    _titleCtrl.dispose();
    super.dispose();
  }

  void _moveToTier(AnimeModel anime, int targetTierIndex) {
    setState(() {
      _unranked.removeWhere((a) => a.id == anime.id);
      for (int i = 0; i < _rows.length; i++) {
        final nextList = List<AnimeModel>.from(_rows[i].animes)
          ..removeWhere((a) => a.id == anime.id);
        _rows[i] = _rows[i].copyWith(animes: nextList);
      }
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

  void _removeFromUnranked(AnimeModel anime) {
    setState(() {
      _unranked.removeWhere((a) => a.id == anime.id);
    });
  }

  void _loadSavedTierList(CommunityTierListModel saved, {required bool asOwner}) {
    final byTier = <String, List<AnimeModel>>{
      for (final r in saved.rows) r.tier.toUpperCase(): List<AnimeModel>.from(r.animes),
    };
    final placedIds = <int>{
      for (final list in byTier.values)
        for (final a in list) a.id,
    };
    setState(() {
      _editingTierListId = asOwner ? saved.id : null;
      _visibility = asOwner ? saved.visibility : 'private';
      _titleCtrl.text = asOwner ? saved.title : '${saved.title} (Copy)';
      _rows = [
        for (final entry in _tierColors.entries)
          TierRowModel(
            tier: entry.key,
            color: entry.value,
            animes: byTier[entry.key] ?? const [],
          ),
      ];
      _unranked.removeWhere((a) => placedIds.contains(a.id));
    });
    AniToast.success(
      context,
      asOwner ? 'Loaded "${saved.title}" for editing' : 'Cloned "${saved.title}" onto board',
    );
  }

  void _showTierPicker(AnimeModel anime) {
    AniBottomSheet.show(
      context: context,
      title: 'Assign to Tier',
      subtitle: anime.displayTitle,
      icon: Symbols.leaderboard,
      child: Builder(
        builder: (dialogCtx) => Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Wrap(
              spacing: 12,
              runSpacing: 12,
              alignment: WrapAlignment.center,
              children: List.generate(_rows.length, (idx) {
                final r = _rows[idx];
                return InkWell(
                  onTap: () {
                    AniDialog.pop(dialogCtx);
                    _moveToTier(anime, idx);
                  },
                  borderRadius: BorderRadius.circular(14),
                  child: Container(
                    width: 56,
                    height: 56,
                    decoration: BoxDecoration(
                      color: r.color,
                      borderRadius: BorderRadius.circular(14),
                      boxShadow: [
                        BoxShadow(
                          color: r.color.withValues(alpha: 0.35),
                          blurRadius: 10,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      r.tier,
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w900,
                        color: ThemeData.estimateBrightnessForColor(r.color) == Brightness.dark
                            ? Colors.white
                            : Colors.black87,
                      ),
                    ),
                  ),
                );
              }),
            ),
            const SizedBox(height: 16),
            AniButton.ghost(
              icon: Symbols.delete_outline,
              label: 'Remove from Unranked Tray',
              onPressed: () {
                AniDialog.pop(dialogCtx);
                _removeFromUnranked(anime);
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _addCandidateFromCatalog(List<AnimeModel> initialSuggestions) async {
    final picked = await AnimeCatalogPickerDialog.show(
      context,
      ref,
      title: 'Add Anime to Tier List',
      initialSuggestions: initialSuggestions.take(10).toList(),
    );
    if (picked == null || !mounted) return;
    final alreadyPlaced = _rows.any((r) => r.animes.any((a) => a.id == picked.id)) ||
        _unranked.any((a) => a.id == picked.id);
    if (alreadyPlaced) {
      AniToast.info(context, '${picked.displayTitle} is already on the board.');
      return;
    }
    setState(() {
      _unranked.insert(0, picked);
    });
    _showTierPicker(picked);
  }

  void _loadSuggestions(List<AnimeModel> candidates) {
    if (candidates.isEmpty) {
      AniToast.info(context, 'No suggestions loaded yet. Use Add Anime to search the catalog.');
      return;
    }
    final existingIds = <int>{
      for (final r in _rows)
        for (final a in r.animes) a.id,
      for (final a in _unranked) a.id,
    };
    final toAdd = candidates.where((a) => !existingIds.contains(a.id)).take(12).toList();
    if (toAdd.isEmpty) {
      AniToast.info(context, 'All suggested titles are already on your board.');
      return;
    }
    setState(() {
      _unranked.addAll(toAdd);
    });
    AniToast.success(context, 'Added ${toAdd.length} anime to unranked tray');
  }

  Future<void> _saveTierList({required String visibility, bool copyToClipboard = false}) async {
    if (_isSaving) return;
    final title = _titleCtrl.text.trim();
    if (title.length < 2) {
      AniToast.warning(context, 'Enter a tier list title (at least 2 characters).');
      return;
    }
    final totalRanked = _rows.fold<int>(0, (sum, r) => sum + r.animes.length);
    if (totalRanked == 0) {
      AniToast.warning(context, 'Rank at least 1 anime in S–D tiers before saving.');
      return;
    }

    final userObj = ref.read(currentUserProvider);
    final user = userObj?.username ?? 'Otaku';

    if (copyToClipboard) {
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
    }

    if (userObj == null) {
      AniToast.info(context, 'Sign in to save your tier list to your account.');
      context.push(AppRoutes.login);
      return;
    }

    setState(() => _isSaving = true);
    final saved = await ref.read(tierListActionsProvider.notifier).saveTierList(
          existingId: _editingTierListId,
          title: title,
          visibility: visibility,
          rows: _rows,
        );
    if (!mounted) return;
    setState(() {
      _isSaving = false;
      if (saved != null) {
        _editingTierListId = saved.id;
        _visibility = saved.visibility;
      }
    });
    if (saved != null) {
      AniToast.success(
        context,
        visibility == 'public'
            ? 'Saved & published "${saved.title}"!'
            : 'Saved "${saved.title}" to My Tier Lists!',
      );
    } else {
      AniToast.error(context, 'Could not save tier list. Please try again.');
    }
  }

  void _showSavedAndCommunitySheet() {
    ref.invalidate(myTierListsProvider);
    ref.invalidate(communityTierListsProvider);
    var activeScope = ref.read(currentUserProvider) != null ? 'mine' : 'community';

    AniBottomSheet.show(
      context: context,
      title: 'Saved & Community Tier Lists',
      subtitle: 'Load saved boards to continue editing or explore community rankings',
      icon: Symbols.bookmarks,
      child: StatefulBuilder(
        builder: (ctx, setSheetState) {
          return Consumer(
            builder: (ctx, sheetRef, _) {
              final currentUser = sheetRef.watch(currentUserProvider);
              final asyncLists = activeScope == 'mine'
                  ? sheetRef.watch(myTierListsProvider)
                  : sheetRef.watch(communityTierListsProvider);
              final theme = Theme.of(ctx);
              final cs = theme.colorScheme;

              return SizedBox(
                height: 380,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        AniFilterChip(
                          label: 'My Saved',
                          isSelected: activeScope == 'mine',
                          onTap: () => setSheetState(() => activeScope = 'mine'),
                        ),
                        const SizedBox(width: 8),
                        AniFilterChip(
                          label: 'Community',
                          isSelected: activeScope == 'community',
                          onTap: () => setSheetState(() => activeScope = 'community'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Expanded(
                      child: activeScope == 'mine' && currentUser == null
                          ? Center(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    'Sign in to view and manage your saved tier lists.',
                                    style: theme.textTheme.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
                                  ),
                                  const SizedBox(height: 10),
                                  AniButton.primary(
                                    label: 'Sign In',
                                    onPressed: () {
                                      Navigator.of(ctx, rootNavigator: true).pop();
                                      context.push(AppRoutes.login);
                                    },
                                  ),
                                ],
                              ),
                            )
                          : asyncLists.when(
                              loading: () => const Center(child: CircularProgressIndicator()),
                              error: (_, _) => Center(
                                child: AniButton.tonal(
                                  label: 'Retry',
                                  icon: Symbols.refresh,
                                  onPressed: () {
                                    sheetRef.invalidate(myTierListsProvider);
                                    sheetRef.invalidate(communityTierListsProvider);
                                  },
                                ),
                              ),
                              data: (lists) {
                                if (lists.isEmpty) {
                                  return Center(
                                    child: Text(
                                      activeScope == 'mine'
                                          ? 'No saved tier lists yet. Rank anime and tap Save!'
                                          : 'No community tier lists published yet.',
                                      textAlign: TextAlign.center,
                                      style: theme.textTheme.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
                                    ),
                                  );
                                }
                                return ListView.separated(
                                  itemCount: lists.length,
                                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                                  itemBuilder: (_, idx) {
                                    final item = lists[idx];
                                    final isOwner = currentUser != null &&
                                        item.userHandle == currentUser.username;
                                    final previewAnimes = item.rows
                                        .expand((r) => r.animes)
                                        .take(5)
                                        .toList();

                                    return Container(
                                      padding: const EdgeInsets.all(14),
                                      decoration: AppSurfaces.panelDecoration(ctx, radius: 14),
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              Expanded(
                                                child: Text(
                                                  item.title,
                                                  maxLines: 1,
                                                  overflow: TextOverflow.ellipsis,
                                                  style: theme.textTheme.titleSmall?.copyWith(
                                                    fontWeight: FontWeight.w800,
                                                  ),
                                                ),
                                              ),
                                              Container(
                                                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                                decoration: BoxDecoration(
                                                  color: item.visibility == 'private'
                                                      ? cs.surfaceContainerHighest
                                                      : cs.primary.withValues(alpha: 0.14),
                                                  borderRadius: BorderRadius.circular(6),
                                                ),
                                                child: Text(
                                                  item.visibility.toUpperCase(),
                                                  style: TextStyle(
                                                    fontSize: 9.5,
                                                    fontWeight: FontWeight.w700,
                                                    color: item.visibility == 'private'
                                                        ? cs.onSurfaceVariant
                                                        : cs.primary,
                                                  ),
                                                ),
                                              ),
                                              const SizedBox(width: 6),
                                              Text(
                                                '@${item.userHandle}',
                                                style: theme.textTheme.labelSmall?.copyWith(
                                                  color: cs.primary,
                                                  fontWeight: FontWeight.w700,
                                                ),
                                              ),
                                            ],
                                          ),
                                          if (previewAnimes.isNotEmpty) ...[
                                            const SizedBox(height: 8),
                                            SizedBox(
                                              height: 44,
                                              child: ListView.separated(
                                                scrollDirection: Axis.horizontal,
                                                itemCount: previewAnimes.length,
                                                separatorBuilder: (_, _) => const SizedBox(width: 6),
                                                itemBuilder: (_, aIdx) {
                                                  final a = previewAnimes[aIdx];
                                                  final url = a.coverImageMedium ?? a.coverImageLarge;
                                                  return ClipRRect(
                                                    borderRadius: BorderRadius.circular(6),
                                                    child: SizedBox(
                                                      width: 32,
                                                      height: 44,
                                                      child: url != null && url.isNotEmpty
                                                          ? CachedNetworkImage(
                                                              imageUrl: url,
                                                              fit: BoxFit.cover,
                                                            )
                                                          : Container(
                                                              color: cs.surfaceContainerHigh,
                                                              child: const Icon(Symbols.movie, size: 14),
                                                            ),
                                                    ),
                                                  );
                                                },
                                              ),
                                            ),
                                          ],
                                          const SizedBox(height: 8),
                                          Row(
                                            children: [
                                              Expanded(
                                                child: Wrap(
                                                  spacing: 6,
                                                  runSpacing: 4,
                                                  children: [
                                                    for (final r in item.rows)
                                                      if (r.animeIds.isNotEmpty)
                                                        Container(
                                                          padding: const EdgeInsets.symmetric(
                                                              horizontal: 7, vertical: 2),
                                                          decoration: BoxDecoration(
                                                            color: cs.primary.withValues(alpha: 0.12),
                                                            borderRadius: BorderRadius.circular(6),
                                                          ),
                                                          child: Text(
                                                            '${r.tier}: ${r.animeIds.length}',
                                                            style: theme.textTheme.labelSmall?.copyWith(
                                                              fontWeight: FontWeight.w700,
                                                            ),
                                                          ),
                                                        ),
                                                  ],
                                                ),
                                              ),
                                              AniButton.tonal(
                                                size: AniButtonSize.small,
                                                icon: Symbols.edit_note,
                                                label: isOwner ? 'Load' : 'Clone',
                                                onPressed: () {
                                                  Navigator.of(ctx, rootNavigator: true).pop();
                                                  _loadSavedTierList(item, asOwner: isOwner);
                                                },
                                              ),
                                              if (isOwner) ...[
                                                const SizedBox(width: 4),
                                                IconButton(
                                                  tooltip: 'Delete Tier List',
                                                  visualDensity: VisualDensity.compact,
                                                  icon: Icon(Symbols.delete, size: 18, color: cs.error),
                                                  onPressed: () async {
                                                    final ok = await sheetRef
                                                        .read(tierListActionsProvider.notifier)
                                                        .deleteTierList(item.id);
                                                    if (!ctx.mounted) return;
                                                    if (ok) {
                                                      if (_editingTierListId == item.id) {
                                                        setState(() => _editingTierListId = null);
                                                      }
                                                      AniToast.success(ctx, 'Deleted "${item.title}"');
                                                    } else {
                                                      AniToast.error(ctx, 'Delete failed');
                                                    }
                                                  },
                                                ),
                                              ],
                                            ],
                                          ),
                                        ],
                                      ),
                                    );
                                  },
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
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    // Suggestions remain optional — never auto-dumped onto the board
    final watchlistState = ref.watch(watchlistProvider);
    final bundleState = ref.watch(discoverBundleProvider);
    final List<AnimeModel> suggestions = [];
    if (watchlistState is WatchlistLoaded) {
      suggestions.addAll(watchlistState.data.items.map((w) => w.anime));
    }
    bundleState.whenData((bundle) {
      for (final a in bundle.trending) {
        if (!suggestions.any((c) => c.id == a.id)) suggestions.add(a);
      }
    });

    final totalRanked = _rows.fold<int>(0, (sum, r) => sum + r.animes.length);

    return Scaffold(
      appBar: AppBar(
        title: Text(context.l10n.communityTierListTitle),
        actions: [
          IconButton(
            tooltip: 'Saved & Community Tier Lists',
            icon: const Icon(Symbols.bookmarks),
            onPressed: _showSavedAndCommunitySheet,
          ),
          IconButton(
            tooltip: 'Clear Board',
            icon: const Icon(Symbols.restart_alt),
            onPressed: () {
              setState(() {
                _editingTierListId = null;
                _visibility = 'private';
                _titleCtrl.text = 'Anime Tier List';
                _rows = _defaultEmptyRows();
                _unranked.clear();
              });
              AniToast.info(context, 'Board cleared');
            },
          ),
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: AniButton.tonal(
              size: AniButtonSize.small,
              isLoading: _isSaving,
              label: _editingTierListId != null ? 'Update' : 'Save',
              icon: Symbols.save,
              onPressed: _isSaving ? null : () => _saveTierList(visibility: _visibility),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: AniButton.primary(
              size: AniButtonSize.small,
              isLoading: _isSaving,
              label: 'Share',
              icon: Symbols.share,
              onPressed: _isSaving
                  ? null
                  : () => _saveTierList(visibility: 'public', copyToClipboard: true),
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
                // Title editing bar + visibility toggle
                GlassContainer(
                  borderRadius: BorderRadius.circular(14),
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                  child: Row(
                    children: [
                      Expanded(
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
                      const SizedBox(width: 8),
                      AniFilterChip(
                        icon: _visibility == 'public' ? Symbols.public : Symbols.lock,
                        label: _visibility == 'public' ? 'Public' : 'Private',
                        isSelected: _visibility == 'public',
                        onTap: () => setState(() {
                          _visibility = _visibility == 'public' ? 'private' : 'public';
                        }),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                GlassContainer(
                  borderRadius: BorderRadius.circular(18),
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
                                    color: colorScheme.outlineVariant.withValues(alpha: 0.25),
                                  ),
                                ),
                        ),
                        child: IntrinsicHeight(
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Container(
                                width: 76,
                                color: row.color,
                                alignment: Alignment.center,
                                child: Text(
                                  row.tier,
                                  style: TextStyle(
                                    fontSize: 28,
                                    fontWeight: FontWeight.w900,
                                    color: ThemeData.estimateBrightnessForColor(row.color) ==
                                            Brightness.dark
                                        ? Colors.white
                                        : Colors.black87,
                                  ),
                                ),
                              ),
                              Expanded(
                                child: Container(
                                  color: Colors.transparent,
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                  clipBehavior: Clip.none,
                                  constraints: const BoxConstraints(minHeight: 88),
                                  child: row.animes.isEmpty
                                      ? Center(
                                          child: Text(
                                            'Add anime below to place in ${row.tier}',
                                            style: TextStyle(
                                              fontSize: 11,
                                              color: colorScheme.onSurfaceVariant.withValues(alpha: 0.6),
                                            ),
                                          ),
                                        )
                                      : Wrap(
                                          spacing: 8,
                                          runSpacing: 8,
                                          clipBehavior: Clip.none,
                                          children: row.animes.map((anime) {
                                            final thumb = anime.coverImageMedium ?? anime.coverImageLarge;
                                            return InkWell(
                                              onTap: () => _removeFromTier(anime),
                                              borderRadius: BorderRadius.circular(8),
                                              child: Tooltip(
                                                message: '${anime.displayTitle} (tap to unrank)',
                                                child: Container(
                                                  decoration: BoxDecoration(
                                                    borderRadius: BorderRadius.circular(8),
                                                    boxShadow: [
                                                      BoxShadow(
                                                        color: Colors.black.withValues(alpha: 0.22),
                                                        blurRadius: 4,
                                                        offset: const Offset(0, 2),
                                                      ),
                                                    ],
                                                  ),
                                                  child: ClipRRect(
                                                    borderRadius: BorderRadius.circular(8),
                                                    child: SizedBox(
                                                      width: 60,
                                                      height: 80,
                                                      child: thumb != null && thumb.isNotEmpty
                                                          ? CachedNetworkImage(
                                                              imageUrl: thumb,
                                                              fit: BoxFit.cover,
                                                              errorWidget: (_, _, _) => Container(
                                                                color: colorScheme.surfaceContainerHigh,
                                                                child: const Icon(Symbols.movie, size: 20),
                                                              ),
                                                            )
                                                          : Container(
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
                const SizedBox(height: 24),

                // Unranked Anime Drawer / Tray
                LayoutBuilder(
                  builder: (context, constraints) {
                    final narrow = constraints.maxWidth < 540;
                    final headerText = Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Unranked Tray (${_unranked.length}) · Ranked ($totalRanked)',
                          style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Start with a clean board—pick anime from the catalog or load suggestions.',
                          style: theme.textTheme.bodySmall?.copyWith(color: colorScheme.onSurfaceVariant),
                        ),
                      ],
                    );

                    if (narrow) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          headerText,
                          const SizedBox(height: 12),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              AniButton.outline(
                                size: AniButtonSize.small,
                                icon: Symbols.auto_awesome,
                                label: 'Load Suggestions',
                                onPressed: () => _loadSuggestions(suggestions),
                              ),
                              const SizedBox(width: 10),
                              AniButton.primary(
                                size: AniButtonSize.small,
                                icon: Symbols.add,
                                label: 'Add Anime',
                                onPressed: () => _addCandidateFromCatalog(suggestions),
                              ),
                            ],
                          ),
                        ],
                      );
                    }
                    return Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(child: headerText),
                        const SizedBox(width: 16),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            AniButton.outline(
                              size: AniButtonSize.small,
                              icon: Symbols.auto_awesome,
                              label: 'Load Suggestions',
                              onPressed: () => _loadSuggestions(suggestions),
                            ),
                            const SizedBox(width: 10),
                            AniButton.primary(
                              size: AniButtonSize.small,
                              icon: Symbols.add,
                              label: 'Add Anime',
                              onPressed: () => _addCandidateFromCatalog(suggestions),
                            ),
                          ],
                        ),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 14),

                if (_unranked.isEmpty)
                  GlassContainer(
                    width: double.infinity,
                    borderRadius: BorderRadius.circular(14),
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 28),
                    child: Column(
                      children: [
                        Icon(
                          Symbols.playlist_add,
                          size: 34,
                          color: colorScheme.primary.withValues(alpha: 0.75),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          totalRanked == 0
                              ? 'Your Tier List Board is Empty'
                              : 'All tray candidates are ranked!',
                          style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Tap "Add Anime" to search and rank any title, or "Saved & Community" in the top bar to load a saved list.',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodySmall?.copyWith(color: colorScheme.onSurfaceVariant),
                        ),
                      ],
                    ),
                  )
                else
                  LayoutBuilder(
                    builder: (context, constraints) {
                      const gap = 12.0;
                      final maxW = constraints.maxWidth;
                      final cols = (maxW / 108).floor().clamp(3, 8);
                      final tileW = ((maxW - gap * (cols - 1)) / cols).floorToDouble();

                      return Wrap(
                        spacing: gap,
                        runSpacing: 14,
                        children: _unranked.map((anime) {
                          final thumb = anime.coverImageMedium ?? anime.coverImageLarge;
                          return InkWell(
                            onTap: () => _showTierPicker(anime),
                            borderRadius: BorderRadius.circular(10),
                            child: SizedBox(
                              width: tileW,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(10),
                                    child: AspectRatio(
                                      aspectRatio: 2 / 3,
                                      child: thumb != null && thumb.isNotEmpty
                                          ? CachedNetworkImage(
                                              imageUrl: thumb,
                                              fit: BoxFit.cover,
                                              alignment: const Alignment(0, -0.25),
                                              errorWidget: (_, _, _) => Container(
                                                color: colorScheme.surfaceContainerHigh,
                                                child: const Icon(Symbols.movie),
                                              ),
                                            )
                                          : Container(
                                              color: colorScheme.surfaceContainerHigh,
                                              child: const Icon(Symbols.movie),
                                            ),
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    anime.displayTitle,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 11,
                                      height: 1.25,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        }).toList(),
                      );
                    },
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
