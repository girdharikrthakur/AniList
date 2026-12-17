import 'dart:async';
import 'dart:convert';
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/constants/app_breakpoints.dart';
import 'package:anitrack/core/l10n/app_locale.dart';
import 'package:anitrack/core/providers/feature_flags_provider.dart';
import 'package:anitrack/core/router/guarded_navigation.dart';
import 'package:anitrack/core/router/routes.dart';
import 'package:anitrack/core/theme/app_transitions.dart';
import 'package:anitrack/features/auth/providers/auth_state_provider.dart';
import 'package:anitrack/features/community/models/tier_list_model.dart';
import 'package:anitrack/features/community/providers/tier_list_provider.dart';
import 'package:anitrack/features/community/widgets/community_activity_strip.dart';
import 'package:anitrack/features/community/widgets/community_report_sheet.dart';
import 'package:anitrack/features/discover/providers/discover_providers.dart';
import 'package:anitrack/features/watchlist/providers/watchlist_provider.dart';
import 'package:anitrack/shared/design_system/design_system.dart';
import 'package:anitrack/shared/models/anime_model.dart';
import 'package:anitrack/shared/widgets/ani_network_image.dart';
import 'package:anitrack/shared/widgets/anime_catalog_picker_dialog.dart';
import 'package:anitrack/shared/widgets/glass_container.dart';

enum _TrayCardSize {
  small(
    shortLabel: 'S',
    label: 'Small',
    targetExtent: 68.0,
    minCols: 4,
    maxCols: 18,
    gap: 8.0,
    runSpacing: 10.0,
    radius: 7.0,
    badgePadding: 2.0,
    badgeRadius: 4.0,
    badgeIconSize: 10.5,
    titleFontSize: 9.5,
    titleMaxLines: 1,
  ),
  medium(
    shortLabel: 'M',
    label: 'Medium',
    targetExtent: 102.0,
    minCols: 3,
    maxCols: 12,
    gap: 10.0,
    runSpacing: 12.0,
    radius: 8.5,
    badgePadding: 2.5,
    badgeRadius: 5.0,
    badgeIconSize: 12.0,
    titleFontSize: 10.5,
    titleMaxLines: 2,
  ),
  large(
    shortLabel: 'L',
    label: 'Large',
    targetExtent: 148.0,
    minCols: 2,
    maxCols: 8,
    gap: 12.0,
    runSpacing: 14.0,
    radius: 10.0,
    badgePadding: 3.0,
    badgeRadius: 6.0,
    badgeIconSize: 13.0,
    titleFontSize: 11.0,
    titleMaxLines: 2,
  );

  final String shortLabel;
  final String label;
  final double targetExtent;
  final int minCols;
  final int maxCols;
  final double gap;
  final double runSpacing;
  final double radius;
  final double badgePadding;
  final double badgeRadius;
  final double badgeIconSize;
  final double titleFontSize;
  final int titleMaxLines;

  const _TrayCardSize({
    required this.shortLabel,
    required this.label,
    required this.targetExtent,
    required this.minCols,
    required this.maxCols,
    required this.gap,
    required this.runSpacing,
    required this.radius,
    required this.badgePadding,
    required this.badgeRadius,
    required this.badgeIconSize,
    required this.titleFontSize,
    required this.titleMaxLines,
  });
}

class _TierDragPayload {
  final AnimeModel anime;
  final int? sourceTierIndex;

  const _TierDragPayload({
    required this.anime,
    required this.sourceTierIndex,
  });
}

class TierListStudioScreen extends ConsumerStatefulWidget {
  const TierListStudioScreen({super.key});

  @override
  ConsumerState<TierListStudioScreen> createState() => _TierListStudioScreenState();
}

class _TierListStudioScreenState extends ConsumerState<TierListStudioScreen> {
  final TextEditingController _titleCtrl = TextEditingController(text: 'Anime Tier List');
  final ScrollController _tierBoardScrollCtrl = ScrollController();
  final ScrollController _trayScrollCtrl = ScrollController();
  final GlobalKey _tierBoardViewportKey = GlobalKey();
  final GlobalKey _trayViewportKey = GlobalKey();
  final GlobalKey _boardExportKey = GlobalKey();
  final Map<String, GlobalKey> _rankedTileKeys = {};

  bool _isSaving = false;
  bool _isExporting = false;
  bool _isDragging = false;
  Offset? _lastPointerPos;
  Timer? _autoScrollTimer;
  double _autoScrollDelta = 0;
  ScrollController? _activeAutoScrollCtrl;
  int? _hoveredTierIndex;
  int? _hoveredInsertIndex;
  String? _editingTierListId;
  String _visibility = 'private';
  _TrayCardSize _trayCardSize = _TrayCardSize.small;

  static const Map<String, Color> _tierColors = {
    'S': Color(0xFFFF3366),
    'A': Color(0xFFFF7A00),
    'B': Color(0xFFFFB800),
    'C': Color(0xFF00C853),
    'D': Color(0xFF7C4DFF),
  };

  List<TierRowModel> _defaultEmptyRows() => [
        const TierRowModel(tier: 'S', color: Color(0xFFFF3366), animes: []),
        const TierRowModel(tier: 'A', color: Color(0xFFFF7A00), animes: []),
        const TierRowModel(tier: 'B', color: Color(0xFFFFB800), animes: []),
        const TierRowModel(tier: 'C', color: Color(0xFF00C853), animes: []),
        const TierRowModel(tier: 'D', color: Color(0xFF7C4DFF), animes: []),
      ];

  late List<TierRowModel> _rows = _defaultEmptyRows();
  final List<AnimeModel> _unranked = [];

  @override
  void dispose() {
    _stopAutoScroll();
    _tierBoardScrollCtrl.dispose();
    _trayScrollCtrl.dispose();
    _titleCtrl.dispose();
    super.dispose();
  }

  void _startDrag() {
    if (!_isDragging) {
      setState(() => _isDragging = true);
    }
  }

  void _endDrag() {
    _stopAutoScroll();
    if (!mounted) return;
    if (_isDragging || _hoveredTierIndex != null || _hoveredInsertIndex != null) {
      setState(() {
        _isDragging = false;
        _hoveredTierIndex = null;
        _hoveredInsertIndex = null;
      });
    }
  }

  void _stopAutoScroll() {
    _autoScrollTimer?.cancel();
    _autoScrollTimer = null;
    _autoScrollDelta = 0;
    _activeAutoScrollCtrl = null;
  }

  ({ScrollController controller, double delta})? _detectEdgeScrollTarget(
    Offset globalPos,
  ) {
    final candidates = <(GlobalKey, ScrollController)>[
      (_trayViewportKey, _trayScrollCtrl),
      (_tierBoardViewportKey, _tierBoardScrollCtrl),
    ];
    const edgeThreshold = 42.0;

    for (final (key, ctrl) in candidates) {
      if (!ctrl.hasClients || ctrl.position.maxScrollExtent <= 0.5) continue;
      final box = key.currentContext?.findRenderObject() as RenderBox?;
      if (box == null || !box.hasSize) continue;
      final local = box.globalToLocal(globalPos);
      if (local.dx < 0 ||
          local.dx > box.size.width ||
          local.dy < 0 ||
          local.dy > box.size.height) {
        continue;
      }
      if (local.dy < edgeThreshold) {
        return (controller: ctrl, delta: -10.0);
      }
      if (local.dy > box.size.height - edgeThreshold) {
        return (controller: ctrl, delta: 10.0);
      }
    }
    return null;
  }

  void _handlePointerMove(PointerMoveEvent event) {
    _lastPointerPos = event.position;
    if (!_isDragging) return;

    final target = _detectEdgeScrollTarget(event.position);
    if (target == null) {
      _stopAutoScroll();
      return;
    }

    _activeAutoScrollCtrl = target.controller;
    _autoScrollDelta = target.delta;
    _autoScrollTimer ??= Timer.periodic(const Duration(milliseconds: 24), (_) {
      final ctrl = _activeAutoScrollCtrl;
      if (!mounted || !_isDragging || ctrl == null || !ctrl.hasClients) {
        _stopAutoScroll();
        return;
      }
      final pos = ctrl.position;
      final nextOffset = (ctrl.offset + _autoScrollDelta)
          .clamp(pos.minScrollExtent, pos.maxScrollExtent);
      if ((nextOffset - ctrl.offset).abs() > 0.5) {
        ctrl.jumpTo(nextOffset);
      }
    });
  }

  int? _computeInsertIndexForRow(TierRowModel row, Offset globalPos) {
    if (row.animes.isEmpty) return null;
    for (int i = 0; i < row.animes.length; i++) {
      final key = _rankedTileKeys['${row.tier}_${row.animes[i].id}'];
      final box = key?.currentContext?.findRenderObject() as RenderBox?;
      if (box == null || !box.hasSize) continue;
      final rect = box.localToGlobal(Offset.zero) & box.size;
      if (globalPos.dy >= rect.top - 12 && globalPos.dy <= rect.bottom + 12) {
        if (globalPos.dx < rect.center.dx) {
          return i;
        }
        if (globalPos.dx <= rect.right + 10) {
          return i + 1;
        }
      }
    }
    return row.animes.length;
  }

  void _moveToTier(AnimeModel anime, int targetTierIndex, {int? insertIndex}) {
    setState(() {
      int? previousSameRowIdx;
      if (insertIndex != null) {
        previousSameRowIdx =
            _rows[targetTierIndex].animes.indexWhere((a) => a.id == anime.id);
      }

      _unranked.removeWhere((a) => a.id == anime.id);
      for (int i = 0; i < _rows.length; i++) {
        final nextList = List<AnimeModel>.from(_rows[i].animes)
          ..removeWhere((a) => a.id == anime.id);
        _rows[i] = _rows[i].copyWith(animes: nextList);
      }

      final target = List<AnimeModel>.from(_rows[targetTierIndex].animes);
      if (insertIndex != null) {
        var adjusted = insertIndex;
        if (previousSameRowIdx != null &&
            previousSameRowIdx != -1 &&
            previousSameRowIdx < insertIndex) {
          adjusted -= 1;
        }
        adjusted = adjusted.clamp(0, target.length);
        target.insert(adjusted, anime);
      } else {
        target.add(anime);
      }
      _rows[targetTierIndex] = _rows[targetTierIndex].copyWith(animes: target);
      _hoveredTierIndex = null;
      _hoveredInsertIndex = null;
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
      _hoveredTierIndex = null;
      _hoveredInsertIndex = null;
    });
  }

  Widget _buildCoverImage(
    String? thumb,
    ColorScheme colorScheme, {
    required int memCacheWidth,
    double iconSize = 20,
    Alignment alignment = Alignment.center,
  }) {
    if (thumb != null && thumb.isNotEmpty) {
      return AniNetworkImage(
        imageUrl: thumb,
        memCacheWidth: memCacheWidth,
        fit: BoxFit.cover,
        alignment: alignment,
        showRetryOnError: false,
        errorWidget: Container(
          color: colorScheme.surfaceContainerHigh,
          child: Icon(Symbols.movie, size: iconSize),
        ),
      );
    }
    return Container(
      color: colorScheme.surfaceContainerHigh,
      child: Icon(Symbols.movie, size: iconSize),
    );
  }

  Widget _buildDragFeedback(
    AnimeModel anime,
    ColorScheme colorScheme, {
    double width = 68,
    double height = 96,
  }) {
    final thumb = anime.coverImageMedium ?? anime.coverImageLarge;
    return Material(
      color: Colors.transparent,
      child: IgnorePointer(
        child: Transform.scale(
          scale: 1.06,
          child: Container(
            width: width,
            height: height,
            decoration: BoxDecoration(
              borderRadius: AniSurfaceStyle.mediaBorderRadiusOf(context, compact: true),
              border: Border.all(color: colorScheme.primary, width: 2),
              boxShadow: [
                BoxShadow(
                  color: colorScheme.primary.withValues(alpha: 0.35),
                  blurRadius: 16,
                  offset: const Offset(0, 6),
                ),
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.32),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: AniSurfaceStyle.mediaBorderRadiusOf(context, compact: true),
              child: _buildCoverImage(
                thumb,
                colorScheme,
                memCacheWidth: 240,
                iconSize: 22,
                alignment: const Alignment(0, -0.25),
              ),
            ),
          ),
        ),
      ),
    );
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
    InAppNotification.success(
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
                  borderRadius: AniSurfaceStyle.buttonBorderRadiusOf(context),
                  child: Container(
                    width: 56,
                    height: 56,
                    decoration: BoxDecoration(
                      color: r.color,
                      borderRadius: AniSurfaceStyle.buttonBorderRadiusOf(context),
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
      InAppNotification.info(context, '${picked.displayTitle} is already on the board.');
      return;
    }
    setState(() {
      _unranked.insert(0, picked);
    });
    _showTierPicker(picked);
  }

  void _loadSuggestions(List<AnimeModel> candidates) {
    if (candidates.isEmpty) {
      InAppNotification.info(context, 'No suggestions loaded yet. Use Add Anime to search the catalog.');
      return;
    }
    final existingIds = <int>{
      for (final r in _rows)
        for (final a in r.animes) a.id,
      for (final a in _unranked) a.id,
    };
    final toAdd = candidates.where((a) => !existingIds.contains(a.id)).take(12).toList();
    if (toAdd.isEmpty) {
      InAppNotification.info(context, 'All suggested titles are already on your board.');
      return;
    }
    setState(() {
      _unranked.addAll(toAdd);
    });
    InAppNotification.success(context, 'Added ${toAdd.length} anime to unranked tray');
  }

  Future<void> _saveTierList({required String visibility, bool copyToClipboard = false}) async {
    if (_isSaving) return;
    final title = _titleCtrl.text.trim();
    if (title.length < 2) {
      InAppNotification.warning(context, 'Enter a tier list title (at least 2 characters).');
      return;
    }
    final totalRanked = _rows.fold<int>(0, (sum, r) => sum + r.animes.length);
    if (totalRanked == 0) {
      InAppNotification.warning(context, 'Rank at least 1 anime in S–D tiers before saving.');
      return;
    }

    final userObj = ref.read(currentUserProvider);
    final user = userObj?.username ?? 'Otaku';

    if (copyToClipboard) {
      final textSummary = _buildExportTextSummary(
        title: title,
        userHandle: user,
        rows: _rows,
      );
      await Clipboard.setData(ClipboardData(text: textSummary));
      if (!mounted) return;
      InAppNotification.success(context, 'Tier list text card copied to clipboard!');
    }

    if (userObj == null) {
      InAppNotification.info(context, 'Sign in to save your tier list to your account.');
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
      InAppNotification.success(
        context,
        visibility == 'public'
            ? 'Saved & published "${saved.title}"!'
            : 'Saved "${saved.title}" to My Tier Lists!',
      );
    } else {
      InAppNotification.error(context, 'Could not save tier list. Please try again.');
    }
  }

  void _closeModalContext(BuildContext? modalCtx) {
    if (modalCtx == null || !modalCtx.mounted) return;
    final route = ModalRoute.of(modalCtx);
    final nav = Navigator.maybeOf(modalCtx);
    if (route == null || nav == null || !route.isActive) return;
    if (route.isCurrent) {
      nav.pop();
    } else {
      nav.removeRoute(route);
    }
  }

  Future<T?> _showAdaptiveTierModal<T>({
    required IconData icon,
    required String title,
    String? subtitle,
    double desktopMaxWidth = 760.0,
    double mobileMaxWidth = 640.0,
    double initialChildSize = 0.78,
    required Widget Function(BuildContext modalCtx) builder,
  }) {
    final isDesktopModal =
        MediaQuery.sizeOf(context).width >= AppBreakpoints.tablet;
    if (!isDesktopModal) {
      return AniBottomSheet.show<T>(
        context: context,
        icon: icon,
        title: title,
        subtitle: subtitle,
        maxWidth: mobileMaxWidth,
        initialChildSize: initialChildSize,
        child: Builder(builder: builder),
      );
    }

    return showAniDialog<T>(
      context: context,
      builder: (dialogCtx) {
        final theme = Theme.of(dialogCtx);
        final colorScheme = theme.colorScheme;
        final maxH = (MediaQuery.sizeOf(dialogCtx).height * 0.84).clamp(320.0, 760.0);

        return Dialog(
          backgroundColor: Colors.transparent,
          insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: desktopMaxWidth,
              maxHeight: maxH,
            ),
            child: Container(
              decoration: BoxDecoration(
                gradient: AppSurfaces.cardGradient(
                  dialogCtx,
                  tier: GlassSurfaceTier.overlay,
                ),
                borderRadius: AniSurfaceStyle.dialogBorderRadiusOf(dialogCtx),
                border: Border.all(
                  color: AppSurfaces.borderColor(
                    dialogCtx,
                    tier: GlassSurfaceTier.overlay,
                  ),
                ),
                boxShadow: AppShadows.elevation2(dialogCtx),
              ),
              clipBehavior: Clip.antiAlias,
              child: GlassSurfaceScope(
                insideGlassSurface: true,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 16, 12, 12),
                      child: Row(
                        children: [
                          Container(
                            width: 34,
                            height: 34,
                            decoration: BoxDecoration(
                              color: colorScheme.primary.withValues(alpha: 0.14),
                              borderRadius: AniSurfaceStyle.mediaBorderRadiusOf(dialogCtx, compact: true),
                            ),
                            child: Icon(icon, size: 18, color: colorScheme.primary),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                if (subtitle != null && subtitle.trim().isNotEmpty) ...[
                                  const SizedBox(height: 2),
                                  Text(
                                    subtitle,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: 'Close',
                            icon: const Icon(Symbols.close, size: 18),
                            onPressed: () => _closeModalContext(dialogCtx),
                          ),
                        ],
                      ),
                    ),
                    Divider(
                      height: 1,
                      thickness: 1,
                      color: colorScheme.outlineVariant.withValues(alpha: 0.25),
                    ),
                    Flexible(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
                        child: Builder(builder: builder),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  void _showSavedAndCommunitySheet() {
    ref.invalidate(filteredTierListsProvider);
    ref.invalidate(myTierListsProvider);
    ref.invalidate(communityTierListsProvider);
    ref.invalidate(bookmarkedTierListsProvider);
    var activeScope = ref.read(currentUserProvider) != null ? 'mine' : 'community';
    var activeSort = 'newest';
    final searchCtrl = TextEditingController();
    var searchQuery = '';

    _showAdaptiveTierModal(
      icon: Symbols.bookmarks,
      title: 'Saved & Community Tier Lists',
      subtitle: 'Search, bookmark, remix, or discuss community rankings',
      desktopMaxWidth: 780,
      builder: (modalCtx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          return Consumer(
            builder: (ctx, sheetRef, _) {
              final currentUser = sheetRef.watch(currentUserProvider);
              final flags = sheetRef.watch(featureFlagsProvider);
              final asyncLists = switch (activeScope) {
                'mine' => sheetRef.watch(myTierListsProvider),
                'bookmarked' => sheetRef.watch(bookmarkedTierListsProvider),
                _ => (activeSort == 'newest' && searchQuery.isEmpty)
                    ? sheetRef.watch(communityTierListsProvider)
                    : sheetRef.watch(
                        filteredTierListsProvider((
                          scope: activeScope,
                          sort: activeSort,
                          query: searchQuery,
                        )),
                      ),
              };
              final theme = Theme.of(ctx);
              final cs = theme.colorScheme;
              final isDesktop =
                  MediaQuery.sizeOf(ctx).width >= AppBreakpoints.tablet;

              return SizedBox(
                height: isDesktop ? 510 : 420,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        AniFilterChip(
                          label: 'My Saved',
                          isSelected: activeScope == 'mine',
                          onTap: () => setSheetState(() => activeScope = 'mine'),
                        ),
                        AniFilterChip(
                          label: 'Community',
                          isSelected: activeScope == 'community',
                          onTap: () => setSheetState(() => activeScope = 'community'),
                        ),
                        if (currentUser != null && flags.isCommunityTierListSocialEnabled)
                          AniFilterChip(
                            label: 'Bookmarked',
                            isSelected: activeScope == 'bookmarked',
                            onTap: () => setSheetState(() => activeScope = 'bookmarked'),
                          ),
                      ],
                    ),
                    if (activeScope == 'community') ...[
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: AniTextField(
                              controller: searchCtrl,
                              hintText: 'Search community boards or @handle...',
                              prefixIcon: Symbols.search,
                              onChanged: (v) => setSheetState(() => searchQuery = v.trim()),
                            ),
                          ),
                          const SizedBox(width: 8),
                          AniFilterChip(
                            label: 'Newest',
                            isSelected: activeSort == 'newest',
                            onTap: () => setSheetState(() => activeSort = 'newest'),
                          ),
                          const SizedBox(width: 6),
                          AniFilterChip(
                            label: 'Trending',
                            isSelected: activeSort == 'trending',
                            onTap: () => setSheetState(() => activeSort = 'trending'),
                          ),
                          const SizedBox(width: 6),
                          AniFilterChip(
                            label: 'Remixed',
                            isSelected: activeSort == 'remixed',
                            onTap: () => setSheetState(() => activeSort = 'remixed'),
                          ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 12),
                    Expanded(
                      child: (activeScope == 'mine' || activeScope == 'bookmarked') && currentUser == null
                          ? Center(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    'Sign in to view your saved and bookmarked tier lists.',
                                    style: theme.textTheme.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
                                  ),
                                  const SizedBox(height: 10),
                                  AniButton.primary(
                                    label: 'Sign In',
                                    onPressed: () {
                                      _closeModalContext(modalCtx);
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
                                    sheetRef.invalidate(bookmarkedTierListsProvider);
                                    sheetRef.invalidate(filteredTierListsProvider);
                                  },
                                ),
                              ),
                              data: (lists) {
                                if (lists.isEmpty) {
                                  return Center(
                                    child: Text(
                                      activeScope == 'mine'
                                          ? 'No saved tier lists yet. Rank anime and tap Save!'
                                          : (activeScope == 'bookmarked'
                                              ? 'No bookmarked tier lists yet.'
                                              : 'No community tier lists match your filter.'),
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
                                                child: Row(
                                                  children: [
                                                    if (item.isFeatured) ...[
                                                      Icon(Symbols.diamond, size: 15, color: cs.primary, fill: 1),
                                                      const SizedBox(width: 5),
                                                    ],
                                                    Flexible(
                                                      child: Text(
                                                        item.title,
                                                        maxLines: 1,
                                                        overflow: TextOverflow.ellipsis,
                                                        style: theme.textTheme.titleSmall?.copyWith(
                                                          fontWeight: FontWeight.w800,
                                                        ),
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                              Container(
                                                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                                decoration: BoxDecoration(
                                                  color: item.visibility == 'private'
                                                      ? cs.surfaceContainerHighest
                                                      : cs.primary.withValues(alpha: 0.14),
                                                  borderRadius: AniSurfaceStyle.badgeBorderRadiusOf(context),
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
                                              InkWell(
                                                onTap: () {
                                                  _closeModalContext(modalCtx);
                                                  GuardedNavigation.openUserProfile(
                                                    context,
                                                    sheetRef,
                                                    identifier: item.userHandle,
                                                  );
                                                },
                                                child: Text(
                                                  '@${item.userHandle}',
                                                  style: theme.textTheme.labelSmall?.copyWith(
                                                    color: cs.primary,
                                                    fontWeight: FontWeight.w700,
                                                  ),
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
                                                    borderRadius: AniSurfaceStyle.mediaBorderRadiusOf(context, compact: true),
                                                    child: SizedBox(
                                                      width: 32,
                                                      height: 44,
                                                      child: url != null && url.isNotEmpty
                                                          ? AniNetworkImage(
                                                              imageUrl: url,
                                                              memCacheWidth: 96,
                                                              fit: BoxFit.cover,
                                                              showRetryOnError: false,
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
                                          const SizedBox(height: 10),
                                          Wrap(
                                            spacing: 6,
                                            runSpacing: 6,
                                            crossAxisAlignment: WrapCrossAlignment.center,
                                            alignment: WrapAlignment.spaceBetween,
                                            children: [
                                              Wrap(
                                                spacing: 6,
                                                runSpacing: 4,
                                                crossAxisAlignment: WrapCrossAlignment.center,
                                                children: [
                                                  for (final r in item.rows)
                                                    if (r.animeIds.isNotEmpty)
                                                      Container(
                                                        padding: const EdgeInsets.symmetric(
                                                            horizontal: 7, vertical: 2),
                                                        decoration: BoxDecoration(
                                                          color: cs.primary.withValues(alpha: 0.12),
                                                          borderRadius: AniSurfaceStyle.badgeBorderRadiusOf(context),
                                                        ),
                                                        child: Text(
                                                          '${r.tier}: ${r.animeIds.length}',
                                                          style: theme.textTheme.labelSmall?.copyWith(
                                                            fontWeight: FontWeight.w700,
                                                          ),
                                                        ),
                                                      ),
                                                  if (flags.isCommunityTierListSocialEnabled) ...[
                                                    IconButton(
                                                      tooltip: 'Like (${item.likesCount})',
                                                      visualDensity: VisualDensity.compact,
                                                      icon: Icon(
                                                        Symbols.favorite,
                                                        size: 16,
                                                        fill: item.viewerLiked ? 1 : 0,
                                                        color: item.viewerLiked ? cs.error : cs.onSurfaceVariant,
                                                      ),
                                                      onPressed: currentUser == null
                                                          ? () => InAppNotification.info(ctx, 'Sign in to like boards.')
                                                          : () => sheetRef
                                                              .read(tierListActionsProvider.notifier)
                                                              .toggleInteraction(item.id, kind: 'like'),
                                                    ),
                                                    Text('${item.likesCount}', style: theme.textTheme.labelSmall),
                                                    IconButton(
                                                      tooltip: 'Bookmark (${item.bookmarksCount})',
                                                      visualDensity: VisualDensity.compact,
                                                      icon: Icon(
                                                        Symbols.bookmark,
                                                        size: 16,
                                                        fill: item.viewerBookmarked ? 1 : 0,
                                                        color: item.viewerBookmarked ? cs.primary : cs.onSurfaceVariant,
                                                      ),
                                                      onPressed: currentUser == null
                                                          ? () => InAppNotification.info(ctx, 'Sign in to bookmark boards.')
                                                          : () => sheetRef
                                                              .read(tierListActionsProvider.notifier)
                                                              .toggleInteraction(item.id, kind: 'bookmark'),
                                                    ),
                                                  ],
                                                ],
                                              ),
                                              Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  AniButton.outline(
                                                    key: ValueKey('saved_tier_view_${item.id}'),
                                                    size: AniButtonSize.small,
                                                    icon: Symbols.visibility,
                                                    label: 'View',
                                                    onPressed: () {
                                                      _showTierListViewer(
                                                        item,
                                                        isOwner: isOwner,
                                                        parentModalContext: modalCtx,
                                                      );
                                                    },
                                                  ),
                                                  const SizedBox(width: 6),
                                                  AniButton.tonal(
                                                    key: ValueKey('saved_tier_load_${item.id}'),
                                                    size: AniButtonSize.small,
                                                    icon: Symbols.edit_note,
                                                    label: isOwner ? 'Load' : 'Remix',
                                                    onPressed: () async {
                                                      if (!isOwner && currentUser != null && flags.isCommunityTierListSocialEnabled) {
                                                        final remixed = await sheetRef
                                                            .read(tierListActionsProvider.notifier)
                                                            .remixTierList(item.id);
                                                        if (!ctx.mounted) return;
                                                        if (remixed != null) {
                                                          _closeModalContext(modalCtx);
                                                          _loadSavedTierList(remixed, asOwner: true);
                                                          InAppNotification.success(ctx, 'Remixed template into your studio!');
                                                          return;
                                                        }
                                                      }
                                                      _closeModalContext(modalCtx);
                                                      _loadSavedTierList(item, asOwner: isOwner);
                                                    },
                                                  ),
                                                  if (currentUser != null && flags.isCommunityReportingEnabled) ...[
                                                    const SizedBox(width: 4),
                                                    IconButton(
                                                      tooltip: 'Report Board',
                                                      visualDensity: VisualDensity.compact,
                                                      icon: Icon(Symbols.flag, size: 16, color: cs.onSurfaceVariant),
                                                      onPressed: () => showCommunityReportSheet(
                                                        ctx,
                                                        sheetRef,
                                                        targetType: 'tier_list',
                                                        targetId: item.id,
                                                        targetTitle: item.title,
                                                        activeRoute: AppRoutes.tierList,
                                                      ),
                                                    ),
                                                  ],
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
                                                          InAppNotification.success(ctx, 'Deleted "${item.title}"');
                                                        } else {
                                                          InAppNotification.error(ctx, 'Delete failed');
                                                        }
                                                      },
                                                    ),
                                                  ],
                                                ],
                                              ),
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
    final isCompactHeader = MediaQuery.sizeOf(context).width < 720;
    final activeHandle = ref.read(currentUserProvider)?.username ?? 'Otaku';
    final activeTitle =
        _titleCtrl.text.trim().isEmpty ? 'Anime Tier List' : _titleCtrl.text.trim();

    return Scaffold(
      appBar: AppBar(
        title: Text(context.l10n.communityTierListTitle),
        actions: [
          isCompactHeader
              ? IconButton(
                  tooltip: 'Saved & Community Tier Lists',
                  icon: const Icon(Symbols.bookmarks),
                  onPressed: _showSavedAndCommunitySheet,
                )
              : Tooltip(
                  message: 'Saved & Community Tier Lists',
                  child: Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: AniButton.outline(
                      size: AniButtonSize.small,
                      icon: Symbols.bookmarks,
                      label: 'Saved',
                      onPressed: _showSavedAndCommunitySheet,
                    ),
                  ),
                ),
          isCompactHeader
              ? IconButton(
                  tooltip: 'Export Tier List',
                  icon: const Icon(Symbols.download),
                  onPressed: _isExporting
                      ? null
                      : () => _showExportOptionsSheet(
                            boundaryKey: _boardExportKey,
                            title: activeTitle,
                            visibility: _visibility,
                            userHandle: activeHandle,
                            rows: _rows,
                          ),
                )
              : Tooltip(
                  message: 'Export Tier List',
                  child: Padding(
                    padding: const EdgeInsets.only(right: 4),
                    child: AniButton.outline(
                      size: AniButtonSize.small,
                      isLoading: _isExporting,
                      icon: Symbols.download,
                      label: 'Export',
                      onPressed: _isExporting
                          ? null
                          : () => _showExportOptionsSheet(
                                boundaryKey: _boardExportKey,
                                title: activeTitle,
                                visibility: _visibility,
                                userHandle: activeHandle,
                                rows: _rows,
                              ),
                    ),
                  ),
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
              InAppNotification.info(context, 'Board cleared');
            },
          ),
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: AniButton.tonal(
              size: AniButtonSize.small,
              isLoading: _isSaving,
              label: _editingTierListId != null ? 'Update' : 'Save',
              icon: Symbols.save,
              onPressed: _isSaving
                  ? null
                  : () {
                      final canCreate = ref.read(featureFlagsProvider).isCommunityTierListCreationEnabled;
                      if (!canCreate && _editingTierListId == null) {
                        InAppNotification.info(context, 'Creating new tier lists is currently disabled.');
                        return;
                      }
                      _saveTierList(visibility: _visibility);
                    },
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
                  : () {
                      final canCreate = ref.read(featureFlagsProvider).isCommunityTierListCreationEnabled;
                      if (!canCreate && _editingTierListId == null) {
                        InAppNotification.info(context, 'Creating new tier lists is currently disabled.');
                        return;
                      }
                      _saveTierList(visibility: 'public', copyToClipboard: true);
                    },
            ),
          ),
        ],
      ),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: AniSurfaceStyle.maxContentWidthOf(context),
          ),
          child: Listener(
            onPointerMove: _handlePointerMove,
            onPointerUp: (_) => _stopAutoScroll(),
            onPointerCancel: (_) => _stopAutoScroll(),
            child: LayoutBuilder(
              builder: (context, bodyConstraints) {
                final bodyHeight = bodyConstraints.hasBoundedHeight
                    ? bodyConstraints.maxHeight
                    : 840.0;
                final isCompactViewport =
                    bodyConstraints.maxWidth < 540 || bodyHeight < 640;
                final outerPad = isCompactViewport ? 12.0 : 16.0;
                final sectionGap = isCompactViewport ? 10.0 : 14.0;
                final tierRowMinHeight = bodyHeight < 800 ? 74.0 : 84.0;
                final minTrayHeight =
                    (bodyHeight * 0.30).clamp(170.0, 290.0);
                final estimatedTopChrome = outerPad * 2 + 52.0 + sectionGap * 2;
                final maxTierBoardHeight =
                    (bodyHeight - estimatedTopChrome - minTrayHeight)
                        .clamp(190.0, 580.0);

                return Padding(
                  padding: EdgeInsets.all(outerPad),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const CommunityActivityStrip(activeId: 'tier_list'),
                      // Fixed title editing bar + visibility toggle
                      GlassContainer(
                        enableBlur: false,
                        borderRadius: AniSurfaceStyle.panelBorderRadiusOf(context),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 6),
                        child: Row(
                          children: [
                            Expanded(
                              child: AniInputScrollGuard(
                                child: TextField(
                                  controller: _titleCtrl,
                                  scrollPhysics: aniInputScrollPhysics,
                                  decoration: aniBorderlessInputDecoration(
                                    isDense: false,
                                    contentPadding: const EdgeInsets.fromLTRB(
                                      0,
                                      12,
                                      12,
                                      12,
                                    ),
                                    prefixIcon:
                                        const Icon(Symbols.title, size: 20),
                                    hintText: 'Enter tier list title...',
                                  ),
                                  style: theme.textTheme.titleMedium
                                      ?.copyWith(fontWeight: FontWeight.bold),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            AniFilterChip(
                              icon: _visibility == 'public'
                                  ? Symbols.public
                                  : Symbols.lock,
                              label: _visibility == 'public'
                                  ? 'Public'
                                  : 'Private',
                              isSelected: _visibility == 'public',
                              onTap: () => setState(() {
                                _visibility = _visibility == 'public'
                                    ? 'private'
                                    : 'public';
                              }),
                            ),
                          ],
                        ),
                      ),
                      SizedBox(height: sectionGap),

                      // Pinned Tier List Board (overflow-guarded only on tiny screens)
                      ConstrainedBox(
                        constraints:
                            BoxConstraints(maxHeight: maxTierBoardHeight),
                        child: RepaintBoundary(
                          key: _boardExportKey,
                          child: GlassContainer(
                            enableBlur: false,
                            child: SingleChildScrollView(
                              key: _tierBoardViewportKey,
                              controller: _tierBoardScrollCtrl,
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: List.generate(_rows.length, (index) {
                                final row = _rows[index];
                                final isLast = index == _rows.length - 1;

                        return DragTarget<_TierDragPayload>(
                          key: ValueKey('tier_drop_${row.tier}'),
                          onWillAcceptWithDetails: (_) => true,
                          onMove: (details) {
                            final pointer = _lastPointerPos ?? details.offset;
                            final nextInsert = _computeInsertIndexForRow(row, pointer);
                            if (_hoveredTierIndex != index ||
                                _hoveredInsertIndex != nextInsert) {
                              setState(() {
                                _hoveredTierIndex = index;
                                _hoveredInsertIndex = nextInsert;
                              });
                            }
                          },
                          onLeave: (_) {
                            if (_hoveredTierIndex == index) {
                              setState(() {
                                _hoveredTierIndex = null;
                                _hoveredInsertIndex = null;
                              });
                            }
                          },
                          onAcceptWithDetails: (details) {
                            final pointer = _lastPointerPos ?? details.offset;
                            final insertIdx = _computeInsertIndexForRow(row, pointer);
                            _moveToTier(
                              details.data.anime,
                              index,
                              insertIndex: insertIdx,
                            );
                          },
                          builder: (context, candidateData, rejectedData) {
                            final isHovered = candidateData.isNotEmpty;
                            return Container(
                              decoration: BoxDecoration(
                                border: isLast
                                    ? null
                                    : Border(
                                        bottom: BorderSide(
                                          color: colorScheme.outlineVariant
                                              .withValues(alpha: 0.25),
                                        ),
                                      ),
                              ),
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 140),
                                decoration: BoxDecoration(
                                  color: isHovered
                                      ? row.color.withValues(alpha: 0.14)
                                      : Colors.transparent,
                                  border: Border.all(
                                    color: isHovered ? row.color : Colors.transparent,
                                    width: 1.5,
                                  ),
                                  borderRadius: index == 0 || isLast
                                      ? AniSurfaceStyle.panelBorderRadiusOf(context)
                                      : AniSurfaceStyle.badgeBorderRadiusOf(context),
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
                                          color: ThemeData.estimateBrightnessForColor(
                                                      row.color) ==
                                                  Brightness.dark
                                              ? Colors.white
                                              : Colors.black87,
                                        ),
                                      ),
                                    ),
                                    Expanded(
                                      child: Container(
                                        color: Colors.transparent,
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 10, vertical: 6),
                                        clipBehavior: Clip.none,
                                        constraints: BoxConstraints(
                                            minHeight: tierRowMinHeight),
                                        child: row.animes.isEmpty
                                            ? Center(
                                                child: Row(
                                                  mainAxisSize: MainAxisSize.min,
                                                  children: [
                                                    if (isHovered) ...[
                                                      Icon(
                                                        Symbols.add_circle,
                                                        size: 16,
                                                        color: row.color,
                                                      ),
                                                      const SizedBox(width: 6),
                                                    ],
                                                    Text(
                                                      isHovered
                                                          ? 'Release to drop into ${row.tier}'
                                                          : 'Drop anime cover here or tap below to place in ${row.tier}',
                                                      style: TextStyle(
                                                        fontSize: 11,
                                                        fontWeight: isHovered
                                                            ? FontWeight.w700
                                                            : FontWeight.normal,
                                                        color: isHovered
                                                            ? row.color
                                                            : colorScheme.onSurfaceVariant
                                                                .withValues(alpha: 0.65),
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              )
                                            : Wrap(
                                                spacing: 8,
                                                runSpacing: 8,
                                                clipBehavior: Clip.none,
                                                children: List.generate(row.animes.length,
                                                    (tileIdx) {
                                                  final anime = row.animes[tileIdx];
                                                  final thumb = anime.coverImageMedium ??
                                                      anime.coverImageLarge;
                                                  final tileKey =
                                                      _rankedTileKeys.putIfAbsent(
                                                    '${row.tier}_${anime.id}',
                                                    GlobalKey.new,
                                                  );
                                                  final showLeftBar = isHovered &&
                                                      _hoveredTierIndex == index &&
                                                      _hoveredInsertIndex == tileIdx;
                                                  final showRightBar = isHovered &&
                                                      _hoveredTierIndex == index &&
                                                      tileIdx == row.animes.length - 1 &&
                                                      _hoveredInsertIndex ==
                                                          row.animes.length;

                                                  final tileRadius = AniSurfaceStyle.mediaBorderRadiusOf(context, compact: true);
                                                  final tileCard = Container(
                                                    key: tileKey,
                                                    decoration: BoxDecoration(
                                                      borderRadius: tileRadius,
                                                      boxShadow: [
                                                        BoxShadow(
                                                          color: Colors.black
                                                              .withValues(alpha: 0.22),
                                                          blurRadius: 4,
                                                          offset: const Offset(0, 2),
                                                        ),
                                                      ],
                                                    ),
                                                    child: ClipRRect(
                                                      borderRadius: tileRadius,
                                                      child: SizedBox(
                                                        width: 60,
                                                        height: 80,
                                                        child: _buildCoverImage(
                                                          thumb,
                                                          colorScheme,
                                                          memCacheWidth: 180,
                                                        ),
                                                      ),
                                                    ),
                                                  );

                                                  return Stack(
                                                    clipBehavior: Clip.none,
                                                    children: [
                                                      MouseRegion(
                                                        cursor: _isDragging
                                                            ? SystemMouseCursors.grabbing
                                                            : SystemMouseCursors.grab,
                                                        child: Draggable<_TierDragPayload>(
                                                          key: ValueKey(
                                                              'tier_tile_${row.tier}_${anime.id}'),
                                                          data: _TierDragPayload(
                                                            anime: anime,
                                                            sourceTierIndex: index,
                                                          ),
                                                          dragAnchorStrategy:
                                                              pointerDragAnchorStrategy,
                                                          onDragStarted: _startDrag,
                                                          onDragEnd: (_) => _endDrag(),
                                                          onDraggableCanceled: (_, _) =>
                                                              _endDrag(),
                                                          onDragCompleted: _endDrag,
                                                          feedback: Transform.translate(
                                                            offset:
                                                                const Offset(-34, -48),
                                                            child: _buildDragFeedback(
                                                              anime,
                                                              colorScheme,
                                                            ),
                                                          ),
                                                          childWhenDragging: Opacity(
                                                            opacity: 0.25,
                                                            child: tileCard,
                                                          ),
                                                          child: InkWell(
                                                            onTap: () =>
                                                                _removeFromTier(anime),
                                                            borderRadius: tileRadius,
                                                            child: Tooltip(
                                                              message:
                                                                  '${anime.displayTitle} (drag to move tier, tap to unrank)',
                                                              child: tileCard,
                                                            ),
                                                          ),
                                                        ),
                                                      ),
                                                      if (showLeftBar)
                                                        Positioned(
                                                          left: -5,
                                                          top: 2,
                                                          bottom: 2,
                                                          child: Container(
                                                            width: 3,
                                                            decoration: BoxDecoration(
                                                              color: row.color,
                                                              borderRadius:
                                                                  BorderRadius.circular(
                                                                      2),
                                                            ),
                                                          ),
                                                        ),
                                                      if (showRightBar)
                                                        Positioned(
                                                          right: -5,
                                                          top: 2,
                                                          bottom: 2,
                                                          child: Container(
                                                            width: 3,
                                                            decoration: BoxDecoration(
                                                              color: row.color,
                                                              borderRadius:
                                                                  BorderRadius.circular(
                                                                      2),
                                                            ),
                                                          ),
                                                        ),
                                                    ],
                                                  );
                                                }),
                                              ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                          },
                        );
                      }),
                              ),
                            ),
                          ),
                        ),
                      ),
                      SizedBox(height: sectionGap),

                      // Independently scrollable Unranked Anime Tray (tier board stays fixed above)
                      Expanded(
                        child: DragTarget<_TierDragPayload>(
                          key: const ValueKey('unranked_tray_drop_target'),
                          onWillAcceptWithDetails: (details) =>
                              details.data.sourceTierIndex != null,
                          onAcceptWithDetails: (details) =>
                              _removeFromTier(details.data.anime),
                          builder: (context, candidateData, rejectedData) {
                            final isTrayHovered = candidateData.isNotEmpty;
                            return AnimatedContainer(
                              duration: const Duration(milliseconds: 140),
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: isTrayHovered
                                    ? colorScheme.primary.withValues(alpha: 0.08)
                                    : Colors.transparent,
                                borderRadius: AniSurfaceStyle.panelBorderRadiusOf(context),
                                border: Border.all(
                                  color: isTrayHovered
                                      ? colorScheme.primary
                                      : Colors.transparent,
                                  width: 1.5,
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  LayoutBuilder(
                                    builder: (context, constraints) {
                                      final narrow = constraints.maxWidth < 680;
                                      final headerText = Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Flexible(
                                                child: Text(
                                                  'Unranked Tray (${_unranked.length}) · Ranked ($totalRanked)',
                                                  style: theme
                                                      .textTheme.titleSmall
                                                      ?.copyWith(
                                                          fontWeight:
                                                              FontWeight.bold),
                                                ),
                                              ),
                                              if (isTrayHovered) ...[
                                                const SizedBox(width: 8),
                                                Container(
                                                  padding: const EdgeInsets.symmetric(
                                                      horizontal: 8,
                                                      vertical: 2),
                                                  decoration: BoxDecoration(
                                                    color: colorScheme.primary
                                                        .withValues(
                                                            alpha: 0.16),
                                                    borderRadius:
                                                        AniSurfaceStyle.chipBorderRadiusOf(context),
                                                  ),
                                                  child: Text(
                                                    'Drop to Unrank',
                                                    style: TextStyle(
                                                      fontSize: 10.5,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                      color:
                                                          colorScheme.primary,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ],
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            isTrayHovered
                                                ? 'Release here to return this anime cover to the Unranked Tray.'
                                                : 'Grab and drop any cover art onto a tier row above, or tap to assign.',
                                            style: theme.textTheme.bodySmall
                                                ?.copyWith(
                                              color: isTrayHovered
                                                  ? colorScheme.primary
                                                  : colorScheme
                                                      .onSurfaceVariant,
                                            ),
                                          ),
                                        ],
                                      );

                                      final trayControls = Wrap(
                                        spacing: 8,
                                        runSpacing: 8,
                                        crossAxisAlignment:
                                            WrapCrossAlignment.center,
                                        children: [
                                          _buildTraySizeSelector(
                                              theme, colorScheme),
                                          AniButton.outline(
                                            size: AniButtonSize.small,
                                            icon: Symbols.lightbulb,
                                            label: 'Load Suggestions',
                                            onPressed: () =>
                                                _loadSuggestions(suggestions),
                                          ),
                                          AniButton.primary(
                                            size: AniButtonSize.small,
                                            icon: Symbols.add,
                                            label: 'Add Anime',
                                            onPressed: () =>
                                                _addCandidateFromCatalog(
                                                    suggestions),
                                          ),
                                        ],
                                      );

                                      if (narrow) {
                                        return Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.stretch,
                                          children: [
                                            headerText,
                                            const SizedBox(height: 10),
                                            trayControls,
                                          ],
                                        );
                                      }
                                      return Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.spaceBetween,
                                        crossAxisAlignment:
                                            CrossAxisAlignment.center,
                                        children: [
                                          Expanded(child: headerText),
                                          const SizedBox(width: 12),
                                          trayControls,
                                        ],
                                      );
                                    },
                                  ),
                                  const SizedBox(height: 10),

                                  // Only this area scrolls the anime cards (lazy GridView.builder)
                                  Expanded(
                                    child: _unranked.isEmpty
                                        ? SingleChildScrollView(
                                            key: _trayViewportKey,
                                            controller: _trayScrollCtrl,
                                            physics:
                                                const AlwaysScrollableScrollPhysics(),
                                            child: GlassContainer(
                                              width: double.infinity,
                                              borderRadius:
                                                  AniSurfaceStyle.panelBorderRadiusOf(context),
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                      horizontal: 20,
                                                      vertical: 24),
                                              child: Column(
                                                children: [
                                                  Icon(
                                                    isTrayHovered
                                                        ? Symbols.move_down
                                                        : Symbols.playlist_add,
                                                    size: 34,
                                                    color: colorScheme.primary
                                                        .withValues(
                                                            alpha: 0.75),
                                                  ),
                                                  const SizedBox(height: 8),
                                                  Text(
                                                    isTrayHovered
                                                        ? 'Release to Unrank'
                                                        : (totalRanked == 0
                                                            ? 'Your Tier List Board is Empty'
                                                            : 'All tray candidates are ranked!'),
                                                    style: theme
                                                        .textTheme.titleSmall
                                                        ?.copyWith(
                                                            fontWeight:
                                                                FontWeight
                                                                    .bold),
                                                  ),
                                                  const SizedBox(height: 4),
                                                  Text(
                                                    isTrayHovered
                                                        ? 'Drop to move this anime back into your Unranked Tray.'
                                                        : 'Tap "Add Anime" to search and rank any title, or "Saved & Community" in the top bar to load a saved list.',
                                                    textAlign: TextAlign.center,
                                                    style: theme
                                                        .textTheme.bodySmall
                                                        ?.copyWith(
                                                            color: colorScheme
                                                                .onSurfaceVariant),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          )
                                        : LayoutBuilder(
                                            builder: (context, constraints) {
                                              final sizeSpec = _trayCardSize;
                                              final maxW = constraints.maxWidth;
                                              final cols = (maxW /
                                                      sizeSpec.targetExtent)
                                                  .floor()
                                                  .clamp(sizeSpec.minCols,
                                                      sizeSpec.maxCols);
                                              final tileW = ((maxW -
                                                          sizeSpec.gap *
                                                              (cols - 1)) /
                                                      cols)
                                                  .floorToDouble();
                                              final textScale =
                                                  MediaQuery.textScalerOf(
                                                          context)
                                                      .scale(1.0)
                                                      .clamp(1.0, 1.35);
                                              final titleGap =
                                                  sizeSpec ==
                                                          _TrayCardSize.small
                                                      ? 4.0
                                                      : 6.0;
                                              final titleHeight = (sizeSpec
                                                              .titleMaxLines *
                                                          sizeSpec
                                                              .titleFontSize *
                                                          1.2 *
                                                          textScale)
                                                      .ceilToDouble() +
                                                  2.0;
                                              final mainAxisExtent =
                                                  tileW * 1.5 +
                                                      titleGap +
                                                      titleHeight;

                                              return GridView.builder(
                                                key: _trayViewportKey,
                                                controller: _trayScrollCtrl,
                                                physics:
                                                    const AlwaysScrollableScrollPhysics(),
                                                addAutomaticKeepAlives: false,
                                                addRepaintBoundaries: true,
                                                itemCount: _unranked.length,
                                                gridDelegate:
                                                    SliverGridDelegateWithFixedCrossAxisCount(
                                                  crossAxisCount: cols,
                                                  crossAxisSpacing:
                                                      sizeSpec.gap,
                                                  mainAxisSpacing:
                                                      sizeSpec.runSpacing,
                                                  mainAxisExtent:
                                                      mainAxisExtent,
                                                ),
                                                itemBuilder: (context, index) {
                                                  final anime = _unranked[index];
                                                  final thumb =
                                                      anime.coverImageMedium ??
                                                          anime.coverImageLarge;
                                                  final posterCard = SizedBox(
                                                    width: tileW,
                                                    child: Column(
                                                      crossAxisAlignment:
                                                          CrossAxisAlignment
                                                              .start,
                                                      children: [
                                                        Builder(
                                                          builder: (context) {
                                                            final cardRadius = AniSurfaceStyle.mediaBorderRadiusOf(
                                                              context,
                                                              compact: sizeSpec != _TrayCardSize.large,
                                                            );
                                                            final badgeRadius = AniSurfaceStyle.badgeBorderRadiusOf(context);
                                                            return Stack(
                                                              children: [
                                                                ClipRRect(
                                                                  borderRadius: cardRadius,
                                                                  child:
                                                                      AspectRatio(
                                                                    aspectRatio:
                                                                        2 / 3,
                                                                    child:
                                                                        _buildCoverImage(
                                                                      thumb,
                                                                      colorScheme,
                                                                      memCacheWidth: sizeSpec ==
                                                                              _TrayCardSize
                                                                                  .small
                                                                          ? 160
                                                                          : 240,
                                                                      alignment:
                                                                          const Alignment(
                                                                              0,
                                                                              -0.25),
                                                                    ),
                                                                  ),
                                                                ),
                                                                Positioned(
                                                                  top: sizeSpec ==
                                                                          _TrayCardSize
                                                                              .small
                                                                      ? 4
                                                                      : 6,
                                                                  right: sizeSpec ==
                                                                          _TrayCardSize
                                                                              .small
                                                                      ? 4
                                                                      : 6,
                                                                  child: Container(
                                                                    padding: EdgeInsets.all(
                                                                        sizeSpec
                                                                            .badgePadding),
                                                                    decoration:
                                                                        BoxDecoration(
                                                                      color: Colors
                                                                          .black
                                                                          .withValues(
                                                                              alpha:
                                                                                  0.52),
                                                                      borderRadius: badgeRadius,
                                                                    ),
                                                                    child: Icon(
                                                                      Symbols
                                                                          .drag_indicator,
                                                                      size: sizeSpec
                                                                          .badgeIconSize,
                                                                      color: Colors
                                                                          .white,
                                                                    ),
                                                                  ),
                                                                ),
                                                              ],
                                                            );
                                                          },
                                                        ),
                                                        SizedBox(
                                                            height: titleGap),
                                                        Text(
                                                          anime.displayTitle,
                                                          maxLines: sizeSpec
                                                              .titleMaxLines,
                                                          overflow: TextOverflow
                                                              .ellipsis,
                                                          style: TextStyle(
                                                            fontSize: sizeSpec
                                                                .titleFontSize,
                                                            height: 1.2,
                                                            fontWeight:
                                                                FontWeight.w600,
                                                          ),
                                                        ),
                                                      ],
                                                    ),
                                                  );

                                                  return MouseRegion(
                                                    cursor: _isDragging
                                                        ? SystemMouseCursors
                                                            .grabbing
                                                        : SystemMouseCursors
                                                            .grab,
                                                    child: Draggable<
                                                        _TierDragPayload>(
                                                      key: ValueKey(
                                                          'unranked_tile_${anime.id}'),
                                                      data: _TierDragPayload(
                                                        anime: anime,
                                                        sourceTierIndex: null,
                                                      ),
                                                      dragAnchorStrategy:
                                                          pointerDragAnchorStrategy,
                                                      onDragStarted: _startDrag,
                                                      onDragEnd: (_) =>
                                                          _endDrag(),
                                                      onDraggableCanceled:
                                                          (_, _) => _endDrag(),
                                                      onDragCompleted:
                                                          _endDrag,
                                                      feedback:
                                                          Transform.translate(
                                                        offset: const Offset(
                                                            -34, -48),
                                                        child:
                                                            _buildDragFeedback(
                                                          anime,
                                                          colorScheme,
                                                        ),
                                                      ),
                                                      childWhenDragging:
                                                          Opacity(
                                                        opacity: 0.28,
                                                        child: posterCard,
                                                      ),
                                                      child: InkWell(
                                                        onTap: () =>
                                                            _showTierPicker(
                                                                anime),
                                                        borderRadius: AniSurfaceStyle.mediaBorderRadiusOf(
                                                          context,
                                                          compact: sizeSpec != _TrayCardSize.large,
                                                        ),
                                                        child: posterCard,
                                                      ),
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
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  /// Segmented 3-option size selector (`S` / `M` / `L`) for the unranked tray cards.
  Widget _buildTraySizeSelector(ThemeData theme, ColorScheme colorScheme) {
    final outerR = AniSurfaceStyle.chipRadiusOf(context);
    final innerR = AniSurfaceStyle.innerRadius(outerR, inset: 2);
    return Container(
      key: const ValueKey('tray_card_size_selector'),
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(outerR),
        border: Border.all(
          color: colorScheme.outlineVariant.withValues(alpha: 0.35),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: _TrayCardSize.values.map((size) {
          final selected = _trayCardSize == size;
          return Tooltip(
            message: '${size.label} cards',
            child: InkWell(
              key: ValueKey('tray_size_${size.name}'),
              borderRadius: BorderRadius.circular(innerR),
              onTap: () => setState(() => _trayCardSize = size),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 140),
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                decoration: BoxDecoration(
                  color: selected ? colorScheme.primary : Colors.transparent,
                  borderRadius: BorderRadius.circular(innerR),
                ),
                child: Text(
                  size.shortLabel,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: selected
                        ? colorScheme.onPrimary
                        : colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  List<TierRowModel> _rowsFromCommunityItem(CommunityTierListModel item) {
    final byTier = <String, List<AnimeModel>>{
      for (final r in item.rows) r.tier.toUpperCase(): r.animes,
    };
    return [
      for (final entry in _tierColors.entries)
        TierRowModel(
          tier: entry.key,
          color: entry.value,
          animes: byTier[entry.key] ?? const [],
        ),
    ];
  }

  String _slugifyTitle(String raw) {
    final slug = raw
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    return slug.isEmpty ? 'anime_tier_list' : slug;
  }

  String _buildExportTextSummary({
    required String title,
    required String userHandle,
    required List<TierRowModel> rows,
  }) {
    final buffer = StringBuffer('$title by @$userHandle\n\n');
    for (final r in rows) {
      if (r.animes.isNotEmpty) {
        buffer.writeln(
          '[${r.tier} Tier]: ${r.animes.map((a) => a.displayTitle).join(', ')}',
        );
      }
    }
    buffer.writeln('\nRanked with AniTrack Tier List Studio');
    return buffer.toString();
  }

  String _buildExportJson({
    required String title,
    required String visibility,
    required String userHandle,
    required List<TierRowModel> rows,
  }) {
    final payload = {
      'title': title,
      'author': '@$userHandle',
      'visibility': visibility,
      'exported_at': DateTime.now().toUtc().toIso8601String(),
      'rows': [
        for (final r in rows)
          {
            'tier': r.tier,
            'anime_ids': [for (final a in r.animes) a.id],
            'animes': [
              for (final a in r.animes)
                {
                  'id': a.id,
                  'title': a.displayTitle,
                  if (a.format != null) 'format': a.format,
                  if (a.avgScore != null) 'avg_score': a.avgScore,
                },
            ],
          },
      ],
    };
    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  Future<void> _exportBoardAsPng({
    required GlobalKey boundaryKey,
    required String title,
    required List<TierRowModel> rows,
  }) async {
    final rankedCount = rows.fold<int>(0, (sum, r) => sum + r.animes.length);
    if (rankedCount == 0) {
      InAppNotification.warning(context, 'Rank at least 1 anime before exporting PNG.');
      return;
    }
    if (_isExporting) return;
    setState(() => _isExporting = true);
    try {
      final boundary =
          boundaryKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (boundary == null) {
        if (mounted) {
          InAppNotification.error(context, 'Tier board preview is not ready to capture.');
        }
        return;
      }

      final ui.Image image = await boundary.toImage(pixelRatio: 2.5);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      if (byteData == null) return;

      final bytes = byteData.buffer.asUint8List();
      final savedPath = await FilePicker.saveFile(
        dialogTitle: 'Export Tier List PNG',
        fileName: '${_slugifyTitle(title)}_tier_list.png',
        type: FileType.custom,
        allowedExtensions: const ['png'],
        bytes: bytes,
      );

      if (!mounted) return;
      if (kIsWeb || (savedPath != null && savedPath.isNotEmpty)) {
        InAppNotification.success(
          context,
          'Exported tier list PNG (${bytes.length ~/ 1024} KB)',
        );
      } else {
        InAppNotification.info(context, 'Export canceled.');
      }
    } catch (_) {
      if (mounted) {
        InAppNotification.error(
          context,
          'Could not export PNG. Check storage permissions and try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  Future<void> _exportBoardAsJson({
    required String title,
    required String visibility,
    required String userHandle,
    required List<TierRowModel> rows,
  }) async {
    final rankedCount = rows.fold<int>(0, (sum, r) => sum + r.animes.length);
    if (rankedCount == 0) {
      InAppNotification.warning(context, 'Rank at least 1 anime before exporting JSON.');
      return;
    }
    try {
      final jsonStr = _buildExportJson(
        title: title,
        visibility: visibility,
        userHandle: userHandle,
        rows: rows,
      );
      final bytes = Uint8List.fromList(utf8.encode(jsonStr));
      final savedPath = await FilePicker.saveFile(
        dialogTitle: 'Export Tier List JSON',
        fileName: '${_slugifyTitle(title)}_tier_list.json',
        type: FileType.custom,
        allowedExtensions: const ['json'],
        bytes: bytes,
      );
      if (!mounted) return;
      if (kIsWeb || (savedPath != null && savedPath.isNotEmpty)) {
        InAppNotification.success(context, 'Exported tier list JSON');
      } else {
        InAppNotification.info(context, 'Export canceled.');
      }
    } catch (_) {
      if (mounted) {
        InAppNotification.error(context, 'Could not export JSON file.');
      }
    }
  }

  void _showExportOptionsSheet({
    required GlobalKey boundaryKey,
    required String title,
    required String visibility,
    required String userHandle,
    required List<TierRowModel> rows,
  }) {
    _showAdaptiveTierModal(
      icon: Symbols.download,
      title: 'Export Tier List',
      subtitle: title,
      desktopMaxWidth: 520,
      builder: (sheetCtx) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildExportOptionTile(
            sheetCtx,
            key: const ValueKey('tier_export_png_btn'),
            icon: Symbols.image,
            title: 'Export as PNG Image',
            subtitle: 'Save a crisp high-resolution image of the S–D board',
            onTap: () {
              _closeModalContext(sheetCtx);
              _exportBoardAsPng(
                boundaryKey: boundaryKey,
                title: title,
                rows: rows,
              );
            },
          ),
          const SizedBox(height: 8),
          _buildExportOptionTile(
            sheetCtx,
            key: const ValueKey('tier_export_json_btn'),
            icon: Symbols.data_object,
            title: 'Export as JSON File',
            subtitle: 'Download structured tiers, titles, and anime IDs',
            onTap: () {
              _closeModalContext(sheetCtx);
              _exportBoardAsJson(
                title: title,
                visibility: visibility,
                userHandle: userHandle,
                rows: rows,
              );
            },
          ),
          const SizedBox(height: 8),
          _buildExportOptionTile(
            sheetCtx,
            key: const ValueKey('tier_export_text_btn'),
            icon: Symbols.content_copy,
            title: 'Copy Text Summary',
            subtitle: 'Copy formatted [S Tier] list to clipboard',
            onTap: () async {
              final rankedCount = rows.fold<int>(
                0,
                (sum, r) => sum + r.animes.length,
              );
              if (rankedCount == 0) {
                InAppNotification.warning(
                  sheetCtx,
                  'Rank at least 1 anime before copying.',
                );
                return;
              }
              final summary = _buildExportTextSummary(
                title: title,
                userHandle: userHandle,
                rows: rows,
              );
              _closeModalContext(sheetCtx);
              await Clipboard.setData(ClipboardData(text: summary));
              if (mounted) {
                InAppNotification.success(context, 'Tier list summary copied!');
              }
            },
          ),
        ],
      ),
    );
  }

  Widget _buildExportOptionTile(
    BuildContext context, {
    required Key key,
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        key: key,
        borderRadius: AniSurfaceStyle.panelBorderRadiusOf(context),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: AppSurfaces.panelDecoration(context),
          child: Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: cs.primary.withValues(alpha: 0.14),
                  borderRadius: AniSurfaceStyle.mediaBorderRadiusOf(context, compact: true),
                ),
                child: Icon(icon, size: 18, color: cs.primary),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      subtitle,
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
      ),
    );
  }

  void _showTierListViewer(
    CommunityTierListModel item, {
    required bool isOwner,
    BuildContext? parentModalContext,
  }) {
    final viewerBoundaryKey = GlobalKey();
    final viewRows = _rowsFromCommunityItem(item);

    _showAdaptiveTierModal(
      icon: Symbols.leaderboard,
      title: item.title,
      subtitle: '@${item.userHandle} · ${item.visibility.toUpperCase()}',
      desktopMaxWidth: 820,
      builder: (viewCtx) {
        final theme = Theme.of(viewCtx);
        final cs = theme.colorScheme;
        final isDesktop =
            MediaQuery.sizeOf(viewCtx).width >= AppBreakpoints.tablet;

        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ConstrainedBox(
              constraints: BoxConstraints(maxHeight: isDesktop ? 480 : 400),
              child: SingleChildScrollView(
                child: RepaintBoundary(
                  key: viewerBoundaryKey,
                  child: Container(
                      decoration: BoxDecoration(
                        color: cs.surface,
                        borderRadius: AniSurfaceStyle.panelBorderRadiusOf(viewCtx),
                        border: Border.all(
                          color: cs.outlineVariant.withValues(alpha: 0.35),
                        ),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: cs.surfaceContainerLow,
                              border: Border(
                                bottom: BorderSide(
                                  color: cs.outlineVariant.withValues(alpha: 0.25),
                                ),
                              ),
                            ),
                            child: Row(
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
                                Text(
                                  '@${item.userHandle}',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: cs.primary,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          for (var idx = 0; idx < viewRows.length; idx++)
                            Container(
                              decoration: BoxDecoration(
                                border: idx == viewRows.length - 1
                                    ? null
                                    : Border(
                                        bottom: BorderSide(
                                          color: cs.outlineVariant
                                              .withValues(alpha: 0.22),
                                        ),
                                      ),
                              ),
                              child: IntrinsicHeight(
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.stretch,
                                  children: [
                                    Container(
                                      width: 52,
                                      color: viewRows[idx].color,
                                      alignment: Alignment.center,
                                      child: Text(
                                        viewRows[idx].tier,
                                        style: TextStyle(
                                          fontSize: 20,
                                          fontWeight: FontWeight.w900,
                                          color:
                                              ThemeData.estimateBrightnessForColor(
                                                        viewRows[idx].color,
                                                      ) ==
                                                      Brightness.dark
                                                  ? Colors.white
                                                  : Colors.black87,
                                        ),
                                      ),
                                    ),
                                    Expanded(
                                      child: Container(
                                        padding: const EdgeInsets.all(8),
                                        constraints: const BoxConstraints(
                                          minHeight: 62,
                                        ),
                                        child: viewRows[idx].animes.isEmpty
                                            ? Align(
                                                alignment: Alignment.centerLeft,
                                                child: Text(
                                                  'Empty',
                                                  style: TextStyle(
                                                    fontSize: 11,
                                                    color: cs.onSurfaceVariant
                                                        .withValues(alpha: 0.6),
                                                  ),
                                                ),
                                              )
                                            : Wrap(
                                                spacing: 8,
                                                runSpacing: 8,
                                                children: viewRows[idx]
                                                    .animes
                                                    .map((anime) {
                                                  final thumb =
                                                      anime.coverImageMedium ??
                                                          anime.coverImageLarge;
                                                  return SizedBox(
                                                    width: 52,
                                                    child: Column(
                                                      mainAxisSize:
                                                          MainAxisSize.min,
                                                      children: [
                                                        ClipRRect(
                                                          borderRadius: AniSurfaceStyle.mediaBorderRadiusOf(viewCtx, compact: true),
                                                          child: SizedBox(
                                                            width: 48,
                                                            height: 64,
                                                            child: _buildCoverImage(
                                                              thumb,
                                                              cs,
                                                              memCacheWidth: 144,
                                                            ),
                                                          ),
                                                        ),
                                                        const SizedBox(height: 3),
                                                        Text(
                                                          anime.displayTitle,
                                                          maxLines: 1,
                                                          overflow: TextOverflow
                                                              .ellipsis,
                                                          textAlign:
                                                              TextAlign.center,
                                                          style: const TextStyle(
                                                            fontSize: 9.5,
                                                            fontWeight:
                                                                FontWeight.w600,
                                                          ),
                                                        ),
                                                      ],
                                                    ),
                                                  );
                                                }).toList(),
                                              ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.end,
                children: [
                  AniButton.outline(
                    key: const ValueKey('viewer_export_btn'),
                    size: AniButtonSize.small,
                    icon: Symbols.download,
                    label: 'Export',
                    onPressed: () => _showExportOptionsSheet(
                      boundaryKey: viewerBoundaryKey,
                      title: item.title,
                      visibility: item.visibility,
                      userHandle: item.userHandle,
                      rows: viewRows,
                    ),
                  ),
                  AniButton.primary(
                    key: const ValueKey('viewer_load_btn'),
                    size: AniButtonSize.small,
                    icon: Symbols.edit_note,
                    label: isOwner ? 'Load into Editor' : 'Remix into Editor',
                    onPressed: () async {
                      if (!isOwner && ref.read(currentUserProvider) != null && ref.read(featureFlagsProvider).isCommunityTierListSocialEnabled) {
                        final remixed = await ref
                            .read(tierListActionsProvider.notifier)
                            .remixTierList(item.id);
                        if (!viewCtx.mounted) return;
                        if (remixed != null) {
                          _closeModalContext(viewCtx);
                          _closeModalContext(parentModalContext);
                          _loadSavedTierList(remixed, asOwner: true);
                          return;
                        }
                      }
                      _closeModalContext(viewCtx);
                      _closeModalContext(parentModalContext);
                      _loadSavedTierList(item, asOwner: isOwner);
                    },
                  ),
                ],
              ),
              if (ref.read(featureFlagsProvider).isCommunityTierListSocialEnabled) ...[
                const SizedBox(height: 16),
                Divider(height: 1, color: cs.outlineVariant.withValues(alpha: 0.3)),
                const SizedBox(height: 12),
                _TierListCommentsSection(tierListId: item.id),
              ],
            ],
          );
        },
    );
  }
}

class _TierListCommentsSection extends ConsumerStatefulWidget {
  final String tierListId;

  const _TierListCommentsSection({required this.tierListId});

  @override
  ConsumerState<_TierListCommentsSection> createState() => _TierListCommentsSectionState();
}

class _TierListCommentsSectionState extends ConsumerState<_TierListCommentsSection> {
  final TextEditingController _ctrl = TextEditingController();
  bool _sending = false;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _submitComment() async {
    final txt = _ctrl.text.trim();
    if (txt.isEmpty || _sending) return;
    setState(() => _sending = true);
    final notifier = ref.read(tierListActionsProvider.notifier);
    final added = await notifier.addComment(widget.tierListId, txt);
    if (!mounted) return;
    setState(() => _sending = false);
    if (added != null) {
      _ctrl.clear();
    } else {
      InAppNotification.error(
        context,
        notifier.lastErrorMessage ?? 'Failed to add comment.',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final commentsAsync = ref.watch(tierListCommentsProvider(widget.tierListId));
    final user = ref.watch(currentUserProvider);
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          'Board Discussion',
          style: theme.textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 8),
        commentsAsync.when(
          loading: () => Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Center(
              child: Text(
                'Loading comments...',
                style: theme.textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant),
              ),
            ),
          ),
          error: (_, _) => const SizedBox.shrink(),
          data: (comments) {
            if (comments.isEmpty) {
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Text(
                  'No comments yet. Share what you would swap!',
                  style: theme.textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                ),
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: comments.take(12).map((c) {
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '@${c.author.username}: ',
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: cs.primary,
                        ),
                      ),
                      Expanded(
                        child: Text(c.body, style: theme.textTheme.bodySmall),
                      ),
                    ],
                  ),
                );
              }).toList(),
            );
          },
        ),
        if (user != null) ...[
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: AniTextField(
                  controller: _ctrl,
                  hintText: 'Comment on this tier list...',
                ),
              ),
              const SizedBox(width: 8),
              AniButton.tonal(
                size: AniButtonSize.small,
                isLoading: _sending,
                icon: Symbols.send,
                label: 'Post',
                onPressed: _sending ? null : _submitComment,
              ),
            ],
          ),
        ],
      ],
    );
  }
}
