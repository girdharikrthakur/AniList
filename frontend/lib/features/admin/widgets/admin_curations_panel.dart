import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/features/admin/providers/admin_provider.dart';
import 'package:anitrack/features/admin/widgets/admin_icons.dart';
import 'package:anitrack/features/admin/widgets/admin_ui.dart';
import 'package:anitrack/features/admin/widgets/hall_of_fame_panel.dart';
import 'package:anitrack/features/auth/models/user_model.dart';
import 'package:anitrack/shared/design_system/design_system.dart';
import 'package:anitrack/shared/widgets/error_state.dart';
import 'package:anitrack/shared/widgets/loading_shimmer.dart';

enum _CurationSubTab { pins, podium }

class AdminCurationsPanel extends ConsumerStatefulWidget {
  final UserModel currentUser;

  const AdminCurationsPanel({super.key, required this.currentUser});

  @override
  ConsumerState<AdminCurationsPanel> createState() => _AdminCurationsPanelState();
}

class _AdminCurationsPanelState extends ConsumerState<AdminCurationsPanel> {
  _CurationSubTab _tab = _CurationSubTab.pins;
  String _surface = 'hero';
  final TextEditingController _slotCtrl = TextEditingController(text: 'hero_1');
  final TextEditingController _animeIdCtrl = TextEditingController();
  final TextEditingController _titleCtrl = TextEditingController();
  final Set<int> _selectedIds = <int>{};

  @override
  void dispose() {
    _slotCtrl.dispose();
    _animeIdCtrl.dispose();
    _titleCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = AdminPalette.of(context);
    final canWrite = widget.currentUser.canManageCatalog;
    final curationsAsync = ref.watch(adminCurationsProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
          child: AdminPageHeader(
            title: 'Spotlights, Pins & Hall of Fame',
            subtitle: 'Pin titles to Discover Hero slides, Collections, and Era Hall of Fame podium slots.',
            icon: AdminIconKind.spotlights,
            actions: [
              AdminSubTabBar<_CurationSubTab>(
                value: _tab,
                items: const [
                  AdminSubTabItem(value: _CurationSubTab.pins, label: 'Spotlight Pins', icon: AdminIconKind.spotlights),
                  AdminSubTabItem(value: _CurationSubTab.podium, label: 'Hall of Fame', icon: AdminIconKind.trophy),
                ],
                onChanged: (v) => setState(() => _tab = v),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (_tab == _CurationSubTab.podium)
          Expanded(child: HallOfFamePanel(currentUser: widget.currentUser))
        else
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (canWrite) ...[
                    AdminCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Create Spotlight / Podium Pin',
                            style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: p.textPrimary),
                          ),
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 10,
                            runSpacing: 10,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              AniDropdown<String>(
                                value: _surface,
                                width: 165,
                                prefixIcon: Symbols.layers,
                                items: const [
                                  AniDropdownItem(value: 'hero', label: 'Discover Hero'),
                                  AniDropdownItem(value: 'podium', label: 'HoF Podium'),
                                  AniDropdownItem(value: 'collection', label: 'Collection'),
                                ],
                                onChanged: (v) => setState(() => _surface = v),
                              ),
                              SizedBox(
                                width: 120,
                                child: AniTextField(
                                  controller: _animeIdCtrl,
                                  keyboardType: TextInputType.number,
                                  hintText: 'Anime ID *',
                                ),
                              ),
                              SizedBox(
                                width: 140,
                                child: AniTextField(
                                  controller: _slotCtrl,
                                  hintText: 'Slot Key',
                                ),
                              ),
                              SizedBox(
                                width: 220,
                                child: AniTextField(
                                  controller: _titleCtrl,
                                  hintText: 'Custom Headline',
                                ),
                              ),
                              AdminActionButton(
                                label: 'Save Pin',
                                icon: AdminIconKind.plus,
                                isPrimary: true,
                                onPressed: () async {
                                  final animeId = int.tryParse(_animeIdCtrl.text.trim());
                                  if (animeId == null || animeId <= 0) {
                                    AniToast.warning(context, 'Enter a valid numeric Anime ID');
                                    return;
                                  }
                                  final ok = await ref.read(adminActionsProvider.notifier).createCuration({
                                    'surface': _surface,
                                    'slot_key': _slotCtrl.text.trim().isEmpty ? 'slot_1' : _slotCtrl.text.trim(),
                                    'anime_id': animeId,
                                    'priority': 1,
                                    'custom_title': _titleCtrl.text.trim().isEmpty ? null : _titleCtrl.text.trim(),
                                    'is_active': true,
                                  });
                                  if (!context.mounted) return;
                                  if (ok) {
                                    _animeIdCtrl.clear();
                                    _titleCtrl.clear();
                                    AniToast.success(context, 'Editorial pin saved');
                                  } else {
                                    AniToast.error(
                                      context,
                                      ref.read(adminActionsProvider.notifier).lastError ?? 'Failed to pin anime',
                                    );
                                  }
                                },
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                  ],

                  if (canWrite && _selectedIds.isNotEmpty) ...[
                    AdminCard(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      borderColor: p.brandBorder,
                      backgroundColor: p.brandSoft,
                      child: Row(
                        children: [
                          Text(
                            '${_selectedIds.length} pin(s) selected',
                            style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: p.textPrimary),
                          ),
                          const Spacer(),
                          AdminActionButton(
                            label: 'Clear',
                            onPressed: () => setState(() => _selectedIds.clear()),
                          ),
                          const SizedBox(width: 8),
                          AdminActionButton(
                            label: 'Bulk Remove',
                            icon: AdminIconKind.trash,
                            isPrimary: true,
                            isDestructive: true,
                            onPressed: () async {
                              final ok = await ref
                                  .read(adminActionsProvider.notifier)
                                  .bulkDeleteCurations(_selectedIds.toList());
                              if (!context.mounted) return;
                              if (ok) {
                                setState(() => _selectedIds.clear());
                                AniToast.success(context, 'Removed selected pins');
                              } else {
                                AniToast.error(context, 'Bulk remove failed');
                              }
                            },
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],

                  curationsAsync.when(
                    loading: () => const ShimmerAdminListSkeleton(itemCount: 4, hasThumbnail: true, shrinkWrap: true, padding: EdgeInsets.zero),
                    error: (e, _) => ErrorStateWidget.fromError(
                      error: e,
                      subject: 'editorial curations',
                      compact: true,
                      onRetry: () => ref.invalidate(adminCurationsProvider),
                    ),
                    data: (items) {
                      if (items.isEmpty) {
                        return const AdminEmptyState(
                          icon: AdminIconKind.spotlights,
                          title: 'No Active Editorial Pins',
                          message: 'Create a Hero, Podium, or Collection pin above to feature titles.',
                        );
                      }
                      return ListView.separated(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: items.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 8),
                        itemBuilder: (_, idx) {
                          final c = items[idx];
                          final selected = _selectedIds.contains(c.id);
                          return AdminCard(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                            borderColor: selected ? p.brandBorder : null,
                            child: Row(
                              children: [
                                if (canWrite)
                                  Checkbox(
                                    value: selected,
                                    activeColor: AdminPalette.orange,
                                    onChanged: (_) => setState(() {
                                      if (selected) {
                                        _selectedIds.remove(c.id);
                                      } else {
                                        _selectedIds.add(c.id);
                                      }
                                    }),
                                  ),
                                AdminStatusPill(
                                  label: c.surface.toUpperCase(),
                                  color: c.surface == 'hero'
                                      ? AdminPalette.orangeBright
                                      : c.surface == 'podium'
                                          ? AdminPalette.amber
                                          : AdminPalette.sky,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        c.customTitle ?? c.animeTitle,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: p.textPrimary),
                                      ),
                                      Text(
                                        'Slot: ${c.slotKey} · Anime #${c.animeId}',
                                        style: TextStyle(fontSize: 11, color: p.textMuted),
                                      ),
                                    ],
                                  ),
                                ),
                                if (canWrite)
                                  IconButton(
                                    tooltip: 'Remove Pin',
                                    icon: const AdminIcon(AdminIconKind.trash, size: 15, color: AdminPalette.rose),
                                    onPressed: () async {
                                      final confirmed = await AniDialog.confirm(
                                        context: context,
                                        icon: Symbols.delete_outline,
                                        title: 'Remove Editorial Pin',
                                        message: 'Remove "${c.customTitle ?? c.animeTitle}" from ${c.surface.toUpperCase()}?',
                                        confirmLabel: 'Remove',
                                        isDestructive: true,
                                      );
                                      if (!confirmed || !context.mounted) return;
                                      final ok = await ref.read(adminActionsProvider.notifier).deleteCuration(c.id);
                                      if (!context.mounted) return;
                                      if (ok) {
                                        AniToast.success(context, 'Removed editorial pin');
                                      } else {
                                        AniToast.error(context, 'Failed to remove pin');
                                      }
                                    },
                                  ),
                              ],
                            ),
                          );
                        },
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
