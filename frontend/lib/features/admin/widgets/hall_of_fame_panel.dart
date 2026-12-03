import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/constants/app_breakpoints.dart';
import 'package:anitrack/core/constants/app_spacing.dart';
import 'package:anitrack/core/providers/dio_provider.dart';
import 'package:anitrack/features/admin/models/admin_models.dart';
import 'package:anitrack/features/admin/providers/admin_provider.dart';
import 'package:anitrack/features/auth/models/user_model.dart';
import 'package:anitrack/shared/design_system/design_system.dart';
import 'package:anitrack/shared/models/anime_model.dart';
import 'package:anitrack/shared/widgets/error_state.dart';
import 'package:anitrack/shared/widgets/loading_shimmer.dart';

class HallOfFamePanel extends ConsumerStatefulWidget {
  final UserModel currentUser;

  const HallOfFamePanel({super.key, required this.currentUser});

  @override
  ConsumerState<HallOfFamePanel> createState() => _HallOfFamePanelState();
}

class _HallOfFamePanelState extends ConsumerState<HallOfFamePanel> {
  String _selectedEra = '2026';

  late final List<String> _erasList = [
    '2026',
    '2025',
    '2024',
    '2023',
    '2022',
    '2021',
    '2020',
    '2010s',
    'Classics',
  ];

  void _openCustomEraDialog() async {
    final controller = TextEditingController();
    try {
      final custom = await AniDialog.show<String>(
        context: context,
        title: 'Select Custom Year / Era',
        subtitle: 'Enter any 4-digit year (e.g. 2027, 2019) or era keyword.',
        icon: Symbols.calendar_month,
        child: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(
            hintText: 'e.g. 2027',
            labelText: 'Year or Era',
          ),
        ),
        actionsBuilder: (dialogCtx) => [
          AniButton.outline(
            label: 'Cancel',
            onPressed: () => AniDialog.pop<String>(dialogCtx),
          ),
          AniButton.primary(
            label: 'Apply',
            icon: Symbols.check,
            onPressed: () {
              final text = controller.text.trim();
              if (text.isNotEmpty) {
                AniDialog.pop<String>(dialogCtx, text);
              }
            },
          ),
        ],
      );
      if (custom != null && custom.isNotEmpty && mounted) {
        setState(() {
          if (!_erasList.contains(custom)) {
            _erasList.insert(0, custom);
          }
          _selectedEra = custom;
        });
      }
    } finally {
      controller.dispose();
    }
  }

  void _onRevertSlot(AdminHallOfFameSlotModel slot) async {
    if (slot.curationId == null) return;
    final confirmed = await AniDialog.show<bool>(
      context: context,
      title: 'Revert Slot #${slot.rank}?',
      subtitle:
          'This will remove the manual pin and revert Slot #${slot.rank} in $_selectedEra to the natural algorithmic top-rated anime.',
      icon: Symbols.undo,
      iconColor: Theme.of(context).colorScheme.primary,
      child: const Text(
        'The natural highest-scoring title for this era will automatically occupy the podium.',
      ),
      actionsBuilder: (dialogCtx) => [
        AniButton.outline(
          label: 'Cancel',
          onPressed: () => AniDialog.pop<bool>(dialogCtx, false),
        ),
        AniButton.primary(
          label: 'Revert to Natural',
          icon: Symbols.check,
          onPressed: () => AniDialog.pop<bool>(dialogCtx, true),
        ),
      ],
    );

    if (confirmed == true && mounted) {
      final ok = await ref.read(adminActionsProvider.notifier).clearHallOfFameSlot(
            curationId: slot.curationId!,
            era: _selectedEra,
          );
      if (mounted) {
        if (ok) {
          AniToast.success(
            context,
            'Slot #${slot.rank} reverted to natural top-rated anime.',
          );
        } else {
          AniToast.error(
            context,
            ref.read(adminActionsProvider.notifier).lastError ?? 'Failed to revert slot',
          );
        }
      }
    }
  }

  void _openAssignDialog(int targetRank, AdminHallOfFameSlotModel? currentSlot) {
    AniDialog.show<void>(
      context: context,
      maxWidth: 580,
      title: 'Assign Podium Slot #$targetRank · $_selectedEra',
      subtitle:
          'Search for an anime from the catalog to pin to position #$targetRank for the $_selectedEra era.',
      icon: Symbols.emoji_events,
      iconColor: _getMedalColor(targetRank),
      child: _AnimeSearchAndAssignDialog(
        era: _selectedEra,
        targetRank: targetRank,
        currentSlot: currentSlot,
      ),
    );
  }

  Color _getMedalColor(int rank) {
    switch (rank) {
      case 1:
        return const Color(0xFFFFD700); // Gold
      case 2:
        return const Color(0xFFC0C0C0); // Silver
      case 3:
        return const Color(0xFFCD7F32); // Bronze
      default:
        return Colors.amber;
    }
  }

  @override
  Widget build(BuildContext context) {
    final hofAsync = ref.watch(adminHallOfFameProvider(_selectedEra));
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final width = MediaQuery.sizeOf(context).width;
    final isTablet = width >= AppBreakpoints.tablet;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header Card
          Card(
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: AppRadius.cardRadius,
              side: BorderSide(color: cs.outlineVariant.withValues(alpha: 0.5)),
            ),
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Row(
                children: [
                  Container(
                    width: 52,
                    height: 52,
                    decoration: BoxDecoration(
                      color: Colors.amber.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Icon(Symbols.emoji_events, color: Colors.amber, size: 30),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Hall of Fame & Era Podiums',
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Inspect, manage, and curate the #1, #2, and #3 podium positions for each anime era. Natural scores populate the slots automatically; pin manual editorial overrides when desired.',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  IconButton(
                    tooltip: 'Refresh Hall of Fame',
                    icon: const Icon(Symbols.refresh),
                    onPressed: () => ref.invalidate(adminHallOfFameProvider(_selectedEra)),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),

          // Era Selector Chips
          Builder(
            builder: (context) {
              final backendEras = hofAsync.valueOrNull?.availableEras ?? [];
              final allEras = {
                ..._erasList,
                ...backendEras,
                if (!_erasList.contains(_selectedEra)) _selectedEra,
              }.toList();

              return Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    'Era / Year:',
                    style: theme.textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(width: 4),
                  for (final era in allEras)
                    ChoiceChip(
                      label: Text(era),
                      selected: _selectedEra == era,
                      onSelected: (selected) {
                        if (selected && _selectedEra != era) {
                          setState(() => _selectedEra = era);
                        }
                      },
                    ),
                  ActionChip(
                    avatar: const Icon(Symbols.add, size: 16),
                    label: const Text('Custom Year'),
                    onPressed: _openCustomEraDialog,
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 24),

          // Podium Presentation
          hofAsync.when(
            loading: () => const _HallOfFameSkeleton(),
            error: (err, _) => ErrorStateWidget.fromError(
              error: err,
              subject: 'Hall of Fame data',
              onRetry: () => ref.invalidate(adminHallOfFameProvider(_selectedEra)),
            ),
            data: (response) {
              final slots = response.slots;
              final slot1 = slots.where((s) => s.rank == 1).firstOrNull;
              final slot2 = slots.where((s) => s.rank == 2).firstOrNull;
              final slot3 = slots.where((s) => s.rank == 3).firstOrNull;

              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Podium Champions · $_selectedEra',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (isTablet)
                    // Desktop / Tablet 3-step podium row: #2 Silver (left), #1 Champion (center), #3 Bronze (right)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Expanded(
                          flex: 10,
                          child: _buildPodiumSlotCard(
                            rank: 2,
                            slot: slot2,
                            theme: theme,
                            cs: cs,
                            isChampion: false,
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          flex: 11,
                          child: _buildPodiumSlotCard(
                            rank: 1,
                            slot: slot1,
                            theme: theme,
                            cs: cs,
                            isChampion: true,
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          flex: 10,
                          child: _buildPodiumSlotCard(
                            rank: 3,
                            slot: slot3,
                            theme: theme,
                            cs: cs,
                            isChampion: false,
                          ),
                        ),
                      ],
                    )
                  else
                    // Mobile stacked view: #1 first, then #2, then #3
                    Column(
                      children: [
                        _buildPodiumSlotCard(
                          rank: 1,
                          slot: slot1,
                          theme: theme,
                          cs: cs,
                          isChampion: true,
                        ),
                        const SizedBox(height: 16),
                        _buildPodiumSlotCard(
                          rank: 2,
                          slot: slot2,
                          theme: theme,
                          cs: cs,
                          isChampion: false,
                        ),
                        const SizedBox(height: 16),
                        _buildPodiumSlotCard(
                          rank: 3,
                          slot: slot3,
                          theme: theme,
                          cs: cs,
                          isChampion: false,
                        ),
                      ],
                    ),
                  const SizedBox(height: AppSpacing.xl),

                  // Active Overrides Summary
                  _buildOverridesTable(slots, theme, cs),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildPodiumSlotCard({
    required int rank,
    required AdminHallOfFameSlotModel? slot,
    required ThemeData theme,
    required ColorScheme cs,
    required bool isChampion,
  }) {
    final medalColor = _getMedalColor(rank);
    final anime = slot?.anime;
    final isPinned = slot?.isPinned ?? false;
    final rankTitle = switch (rank) {
      1 => '#1 Champion',
      2 => '#2 Silver',
      3 => '#3 Bronze',
      _ => '#$rank',
    };
    final rankIcon = switch (rank) {
      1 => Symbols.crown,
      2 => Symbols.military_tech,
      3 => Symbols.military_tech,
      _ => Symbols.workspace_premium,
    };

    return Card(
      elevation: isChampion ? 3 : 1,
      shape: RoundedRectangleBorder(
        borderRadius: AppRadius.cardRadius,
        side: BorderSide(
          color: isChampion ? medalColor : cs.outlineVariant.withValues(alpha: 0.6),
          width: isChampion ? 2.0 : 1.0,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Rank Header Pill
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: medalColor.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: medalColor.withValues(alpha: 0.4)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(rankIcon, color: medalColor, size: 16),
                  const SizedBox(width: 6),
                  Text(
                    rankTitle,
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: medalColor,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // Cover Image
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: Container(
                height: isChampion ? 200 : 170,
                width: double.infinity,
                color: cs.surfaceContainerHighest,
                child: anime?.coverImageLarge != null || anime?.coverImageMedium != null
                    ? CachedNetworkImage(
                        imageUrl: (anime?.coverImageLarge ?? anime?.coverImageMedium)!,
                        fit: BoxFit.cover,
                        memCacheWidth: 400,
                        memCacheHeight: 400,
                        errorWidget: (context, url, error) => const Center(
                          child: Icon(Symbols.movie, size: 40),
                        ),
                      )
                    : const Center(
                        child: Icon(Symbols.movie, size: 40),
                      ),
              ),
            ),
            const SizedBox(height: 12),

            // Title
            Text(
              anime?.displayTitle ?? 'Unassigned / Vacant',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 4),

            // Meta row: Score + Year + Format
            Row(
              children: [
                if (anime?.avgScore != null) ...[
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                    decoration: BoxDecoration(
                      color: cs.primaryContainer.withValues(alpha: 0.5),
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(color: cs.primary.withValues(alpha: 0.3)),
                    ),
                    child: Text(
                      ((anime!.avgScore! > 10.0)
                              ? (anime.avgScore! / 10.0)
                              : anime.avgScore!)
                          .toStringAsFixed(1),
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: cs.primary,
                        fontSize: 11,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
                Text(
                  '${anime?.format ?? 'TV'} · ${anime?.seasonYear ?? ''}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: cs.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),

            // Status Badge: Pinned Override vs Algorithmic
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: isPinned
                    ? Colors.amber.withValues(alpha: 0.15)
                    : cs.primaryContainer.withValues(alpha: 0.4),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    isPinned ? Symbols.push_pin : Symbols.trending_up,
                    size: 14,
                    color: isPinned ? Colors.amber[800] : cs.primary,
                  ),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      isPinned ? 'Pinned Override' : 'Algorithmic Top Rated',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: isPinned ? Colors.amber[800] : cs.primary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (slot?.customTitle != null && slot!.customTitle!.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                'Label: "${slot.customTitle}"',
                style: theme.textTheme.labelSmall?.copyWith(
                  fontStyle: FontStyle.italic,
                  color: cs.onSurfaceVariant,
                ),
              ),
            ],
            const SizedBox(height: 16),

            // Action Buttons
            if (widget.currentUser.canManageCatalog) ...[
              SizedBox(
                width: double.infinity,
                child: AniButton.primary(
                  label: isPinned ? 'Replace Pin' : 'Pin Override',
                  icon: isPinned ? Symbols.swap_horiz : Symbols.push_pin,
                  onPressed: () => _openAssignDialog(rank, slot),
                ),
              ),
              if (isPinned && slot?.curationId != null) ...[
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: AniButton.outline(
                    label: 'Revert to Natural',
                    icon: Symbols.undo,
                    onPressed: () => _onRevertSlot(slot!),
                  ),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildOverridesTable(
    List<AdminHallOfFameSlotModel> slots,
    ThemeData theme,
    ColorScheme cs,
  ) {
    final pinnedSlots = slots.where((s) => s.isPinned).toList();

    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: AppRadius.cardRadius,
        side: BorderSide(color: cs.outlineVariant.withValues(alpha: 0.5)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Symbols.push_pin, size: 20),
                const SizedBox(width: 8),
                Text(
                  'Active Manual Overrides · $_selectedEra',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const Spacer(),
                Text(
                  '${pinnedSlots.length} of ${slots.length} pinned',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: cs.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (pinnedSlots.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Center(
                  child: Text(
                    'No manual pins for $_selectedEra. The podium is 100% powered by real user ratings.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: cs.onSurfaceVariant,
                    ),
                  ),
                ),
              )
            else
              ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: pinnedSlots.length,
                separatorBuilder: (context, index) => const Divider(height: 1),
                itemBuilder: (context, i) {
                  final slot = pinnedSlots[i];
                  return ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: CircleAvatar(
                      backgroundColor: _getMedalColor(slot.rank).withValues(alpha: 0.2),
                      foregroundColor: _getMedalColor(slot.rank),
                      child: Text('#${slot.rank}', style: const TextStyle(fontWeight: FontWeight.bold)),
                    ),
                    title: Text(
                      slot.anime?.displayTitle ?? 'Anime ID: ${slot.anime?.id}',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text(
                      'Curation ID: #${slot.curationId}${slot.customTitle != null ? ' · "${slot.customTitle}"' : ''}',
                    ),
                    trailing: widget.currentUser.canManageCatalog && slot.curationId != null
                        ? AniButton.outline(
                            label: 'Revert',
                            icon: Symbols.undo,
                            onPressed: () => _onRevertSlot(slot),
                          )
                        : null,
                  );
                },
              ),
          ],
        ),
      ),
    );
  }
}

class _AnimeSearchAndAssignDialog extends ConsumerStatefulWidget {
  final String era;
  final int targetRank;
  final AdminHallOfFameSlotModel? currentSlot;

  const _AnimeSearchAndAssignDialog({
    required this.era,
    required this.targetRank,
    this.currentSlot,
  });

  @override
  ConsumerState<_AnimeSearchAndAssignDialog> createState() =>
      _AnimeSearchAndAssignDialogState();
}

class _AnimeSearchAndAssignDialogState
    extends ConsumerState<_AnimeSearchAndAssignDialog> {
  final TextEditingController _searchCtrl = TextEditingController();
  final TextEditingController _customTitleCtrl = TextEditingController();
  Timer? _debounce;
  bool _searching = false;
  bool _submitting = false;
  List<AnimeModel> _results = [];
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    if (widget.currentSlot?.customTitle != null) {
      _customTitleCtrl.text = widget.currentSlot!.customTitle!;
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchCtrl.dispose();
    _customTitleCtrl.dispose();
    super.dispose();
  }

  void _onSearchChanged(String query) {
    _debounce?.cancel();
    if (query.trim().isEmpty) {
      setState(() {
        _results = [];
        _searching = false;
        _errorMessage = null;
      });
      return;
    }

    _debounce = Timer(const Duration(milliseconds: 300), () => _performSearch(query.trim()));
  }

  Future<void> _performSearch(String query) async {
    setState(() {
      _searching = true;
      _errorMessage = null;
    });

    try {
      final dio = ref.read(dioProvider);
      final res = await dio.get('/search', queryParameters: {'q': query, 'per_page': 8});
      final data = res.data as Map<String, dynamic>;
      final items = (data['items'] as List<dynamic>? ?? [])
          .map((e) => AnimeModel.fromJson(e as Map<String, dynamic>))
          .toList();

      if (mounted) {
        setState(() {
          _results = items;
          _searching = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _searching = false;
          _errorMessage = 'Search failed: $e';
        });
      }
    }
  }

  Future<void> _assignAnime(AnimeModel anime) async {
    setState(() => _submitting = true);
    final customTitle = _customTitleCtrl.text.trim();

    final ok = await ref.read(adminActionsProvider.notifier).setHallOfFameSlot(
          animeId: anime.id,
          era: widget.era,
          rank: widget.targetRank,
          customTitle: customTitle.isNotEmpty ? customTitle : null,
        );

    if (mounted) {
      setState(() => _submitting = false);
      if (ok) {
        Navigator.of(context).pop();
        AniToast.success(
          context,
          'Pinned "${anime.displayTitle}" to Slot #${widget.targetRank} (${widget.era})',
        );
      } else {
        AniToast.error(
          context,
          ref.read(adminActionsProvider.notifier).lastError ?? 'Failed to pin anime',
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return SizedBox(
      width: 540,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Optional ribbon / custom title
          TextField(
            controller: _customTitleCtrl,
            decoration: const InputDecoration(
              labelText: 'Custom Ribbon / Subtitle (Optional)',
              hintText: 'e.g. Anime of the Year, Fan Favorite',
              prefixIcon: Icon(Symbols.label),
            ),
          ),
          const SizedBox(height: 12),

          // Search Field
          TextField(
            controller: _searchCtrl,
            autofocus: true,
            onChanged: _onSearchChanged,
            decoration: InputDecoration(
              labelText: 'Search Anime by Title',
              hintText: 'Type romaji or english title...',
              prefixIcon: const Icon(Symbols.search),
              suffixIcon: _searching
                  ? const Padding(
                      padding: EdgeInsets.all(12),
                      child: SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    )
                  : _searchCtrl.text.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Symbols.close),
                          onPressed: () {
                            _searchCtrl.clear();
                            _onSearchChanged('');
                          },
                        )
                      : null,
            ),
          ),
          const SizedBox(height: 16),

          if (_errorMessage != null)
            Text(_errorMessage!, style: TextStyle(color: cs.error))
          else if (_results.isEmpty && _searchCtrl.text.isNotEmpty && !_searching)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: Center(
                child: Text(
                  'No anime matched "${_searchCtrl.text}"',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: cs.onSurfaceVariant,
                  ),
                ),
              ),
            )
          else if (_results.isNotEmpty)
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 320),
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: _results.length,
                separatorBuilder: (context, index) => const Divider(height: 1),
                itemBuilder: (context, i) {
                  final anime = _results[i];
                  final isCurrent = widget.currentSlot?.anime?.id == anime.id;

                  return ListTile(
                    contentPadding: const EdgeInsets.symmetric(vertical: 4),
                    leading: ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: Container(
                        width: 44,
                        height: 60,
                        color: cs.surfaceContainerHighest,
                        child: anime.coverImageMedium != null || anime.coverImageLarge != null
                            ? CachedNetworkImage(
                                imageUrl: (anime.coverImageMedium ?? anime.coverImageLarge)!,
                                fit: BoxFit.cover,
                                memCacheWidth: 90,
                                memCacheHeight: 120,
                              )
                            : const Icon(Symbols.movie, size: 20),
                      ),
                    ),
                    title: Text(
                      anime.displayTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text(
                      '${anime.format ?? 'TV'} · ${anime.seasonYear ?? ''} · Score ${((anime.avgScore ?? 0) > 10.0 ? (anime.avgScore! / 10.0) : (anime.avgScore ?? 0)).toStringAsFixed(1)}',
                    ),
                    trailing: isCurrent
                        ? Chip(
                            label: const Text('Current'),
                            backgroundColor: cs.primaryContainer,
                          )
                        : _submitting
                            ? const SizedBox(
                                width: 24,
                                height: 24,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : AniButton.primary(
                                label: 'Assign',
                                icon: Symbols.check,
                                onPressed: () => _assignAnime(anime),
                              ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}

class _HallOfFameSkeleton extends StatelessWidget {
  const _HallOfFameSkeleton();

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const ShimmerBox(
          width: 200,
          height: 20,
          borderRadius: BorderRadius.all(Radius.circular(4)),
        ),
        const SizedBox(height: 16),
        Row(
          children: const [
            Expanded(
              child: ShimmerBox(
                width: double.infinity,
                height: 340,
                borderRadius: BorderRadius.all(Radius.circular(12)),
              ),
            ),
            SizedBox(width: 16),
            Expanded(
              child: ShimmerBox(
                width: double.infinity,
                height: 380,
                borderRadius: BorderRadius.all(Radius.circular(12)),
              ),
            ),
            SizedBox(width: 16),
            Expanded(
              child: ShimmerBox(
                width: double.infinity,
                height: 320,
                borderRadius: BorderRadius.all(Radius.circular(12)),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
