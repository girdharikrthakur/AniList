import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/theme/app_transitions.dart';
import 'package:anitrack/features/admin/providers/admin_provider.dart';
import 'package:anitrack/features/admin/widgets/admin_icons.dart';
import 'package:anitrack/features/admin/widgets/admin_ui.dart';
import 'package:anitrack/features/admin/widgets/edit_anime_sheet.dart';
import 'package:anitrack/features/auth/models/user_model.dart';
import 'package:anitrack/shared/design_system/design_system.dart';
import 'package:anitrack/shared/widgets/error_state.dart';
import 'package:anitrack/shared/widgets/loading_shimmer.dart';

class AdminCatalogPanel extends ConsumerStatefulWidget {
  final UserModel currentUser;
  final VoidCallback onCreateAnime;
  final VoidCallback onBulkImport;
  final Future<void> Function() onRepairAssets;

  const AdminCatalogPanel({
    super.key,
    required this.currentUser,
    required this.onCreateAnime,
    required this.onBulkImport,
    required this.onRepairAssets,
  });

  @override
  ConsumerState<AdminCatalogPanel> createState() => _AdminCatalogPanelState();
}

class _AdminCatalogPanelState extends ConsumerState<AdminCatalogPanel> {
  final TextEditingController _searchCtrl = TextEditingController();
  String _query = '';
  String _filter = 'all';
  int _page = 1;
  final Set<int> _selectedIds = <int>{};

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = AdminPalette.of(context);
    final canWrite = widget.currentUser.canManageCatalog;
    final catalogAsync = ref.watch(
      adminCatalogProvider((
        q: _query,
        filterBy: _filter,
        sortBy: 'updated_desc',
        page: _page,
      )),
    );

    const filters = [
      ('all', 'All Titles'),
      ('custom', 'Custom'),
      ('missing_cover', 'Missing Cover'),
      ('missing_banner', 'Missing Banner'),
      ('releasing', 'Releasing'),
    ];

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AdminPageHeader(
            title: 'Catalog Grid & Metadata Control',
            subtitle: 'Inspect, curate, edit metadata, backfill artwork, and manage custom anime entries.',
            icon: AdminIconKind.catalog,
            actions: [
              AdminActionButton(
                label: 'Refresh',
                icon: AdminIconKind.refresh,
                onPressed: () => ref.invalidate(adminCatalogProvider),
              ),
              if (canWrite) ...[
                AdminActionButton(
                  label: 'Repair Assets',
                  icon: AdminIconKind.wrench,
                  iconColor: AdminPalette.orangeBright,
                  onPressed: widget.onRepairAssets,
                ),
                AdminActionButton(
                  label: 'Bulk Import',
                  icon: AdminIconKind.download,
                  iconColor: AdminPalette.sky,
                  onPressed: widget.onBulkImport,
                ),
                AdminActionButton(
                  label: 'New Anime',
                  icon: AdminIconKind.plus,
                  isPrimary: true,
                  onPressed: widget.onCreateAnime,
                ),
              ],
            ],
          ),
          const SizedBox(height: 14),

          // Filter & Search Toolbar
          AdminCard(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: AdminSearchInput(
                        controller: _searchCtrl,
                        hintText: 'Search catalog by title or ID...',
                        onChanged: (v) {
                          setState(() {
                            if (v.isEmpty && _query.isNotEmpty) {
                              _query = '';
                              _page = 1;
                            }
                          });
                        },
                        onSubmitted: (v) => setState(() {
                          _query = v.trim();
                          _page = 1;
                        }),
                        onClear: () => setState(() {
                          _query = '';
                          _page = 1;
                        }),
                      ),
                    ),
                    const SizedBox(width: 8),
                    AdminActionButton(
                      label: 'Search',
                      icon: AdminIconKind.search,
                      isPrimary: true,
                      onPressed: () => setState(() {
                        _query = _searchCtrl.text.trim();
                        _page = 1;
                      }),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: filters.map((f) {
                      final active = _filter == f.$1;
                      return Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: InkWell(
                          onTap: () => setState(() {
                            _filter = f.$1;
                            _page = 1;
                          }),
                          borderRadius: BorderRadius.circular(8),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            decoration: BoxDecoration(
                              color: active ? p.brandSoft : Colors.transparent,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: active ? p.brandBorder : p.border),
                            ),
                            child: Text(
                              f.$2,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                                color: active ? p.brand : p.textSecondary,
                              ),
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          if (canWrite && _selectedIds.isNotEmpty) ...[
            AdminCard(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              borderColor: p.brandBorder,
              backgroundColor: p.brandSoft,
              child: Row(
                children: [
                  Text(
                    '${_selectedIds.length} title(s) selected',
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: p.textPrimary),
                  ),
                  const Spacer(),
                  AdminActionButton(
                    label: 'Clear',
                    onPressed: () => setState(() => _selectedIds.clear()),
                  ),
                  const SizedBox(width: 8),
                  AdminActionButton(
                    label: 'Bulk Delete (${_selectedIds.length})',
                    icon: AdminIconKind.trash,
                    isPrimary: true,
                    isDestructive: true,
                    onPressed: () async {
                      final confirmed = await AniDialog.confirm(
                        context: context,
                        icon: Symbols.delete,
                        title: 'Delete ${_selectedIds.length} titles?',
                        message: 'This permanently deletes the selected catalog records.',
                        confirmLabel: 'Delete',
                        isDestructive: true,
                      );
                      if (!confirmed || !mounted) return;
                      final ok = await ref
                          .read(adminActionsProvider.notifier)
                          .bulkDeleteAnime(_selectedIds.toList());
                      if (!context.mounted) return;
                      if (ok) {
                        setState(() => _selectedIds.clear());
                        AniToast.success(context, 'Bulk deleted selected titles');
                      } else {
                        AniToast.error(
                          context,
                          ref.read(adminActionsProvider.notifier).lastError ?? 'Bulk delete failed',
                        );
                      }
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
          ],

          Expanded(
            child: catalogAsync.when(
              loading: () => const ShimmerAdminListSkeleton(hasThumbnail: true),
              error: (e, _) => ErrorStateWidget.fromError(
                error: e,
                subject: 'catalog items',
                compact: true,
                onRetry: () => ref.invalidate(adminCatalogProvider),
              ),
              data: (data) {
                if (data.items.isEmpty) {
                  return const SingleChildScrollView(
                    child: AdminEmptyState(
                      icon: AdminIconKind.catalog,
                      title: 'No Catalog Titles Found',
                      message: 'Adjust your search query or filter preset to inspect matching titles.',
                    ),
                  );
                }

                return Column(
                  children: [
                    Expanded(
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          final cols = constraints.maxWidth >= 1200
                              ? 3
                              : constraints.maxWidth >= 720
                                  ? 2
                                  : 1;
                          if (cols == 1) {
                            return ListView.separated(
                              itemCount: data.items.length,
                              separatorBuilder: (_, _) => const SizedBox(height: 8),
                              itemBuilder: (ctx, idx) => _buildCatalogItemCard(data.items[idx], canWrite, p),
                            );
                          }
                          return GridView.builder(
                            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: cols,
                              crossAxisSpacing: 10,
                              mainAxisSpacing: 10,
                              mainAxisExtent: 104,
                            ),
                            itemCount: data.items.length,
                            itemBuilder: (ctx, idx) => _buildCatalogItemCard(data.items[idx], canWrite, p),
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 10),
                    AdminCard(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Page ${data.page} of ${data.totalPages} · ${data.total} titles',
                              style: TextStyle(
                                fontSize: 12,
                                color: p.textMuted,
                                fontFeatures: const [FontFeature.tabularFigures()],
                              ),
                            ),
                          ),
                          AdminActionButton(
                            label: 'Prev',
                            icon: AdminIconKind.chevronLeft,
                            onPressed: _page > 1 ? () => setState(() => _page--) : null,
                          ),
                          const SizedBox(width: 8),
                          AdminActionButton(
                            label: 'Next',
                            icon: AdminIconKind.chevronRight,
                            onPressed: _page < data.totalPages ? () => setState(() => _page++) : null,
                          ),
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCatalogItemCard(dynamic a, bool canWrite, AdminPalette p) {
    final selected = _selectedIds.contains(a.id);
    final scoreVal = a.avgScore == null
        ? '—'
        : (a.avgScore! > 10.0 ? a.avgScore! / 10.0 : a.avgScore!).toStringAsFixed(1);
    final missingArt = a.coverImageLarge == null || a.bannerImage == null;

    return AdminCard(
      hoverable: true,
      padding: const EdgeInsets.all(10),
      borderColor: selected ? p.brandBorder : null,
      child: Row(
        children: [
          if (canWrite)
            Checkbox(
              value: selected,
              activeColor: AdminPalette.orange,
              onChanged: (_) => setState(() {
                if (selected) {
                  _selectedIds.remove(a.id);
                } else {
                  _selectedIds.add(a.id);
                }
              }),
            ),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: a.coverImageLarge != null
                ? CachedNetworkImage(
                    imageUrl: a.coverImageLarge!,
                    width: 48,
                    height: 68,
                    memCacheWidth: 96,
                    memCacheHeight: 136,
                    fit: BoxFit.cover,
                    placeholder: (_, _) => Container(width: 48, height: 68, color: p.surfaceElevated),
                    errorWidget: (_, _, _) => Container(
                      width: 48,
                      height: 68,
                      color: p.surfaceElevated,
                      alignment: Alignment.center,
                      child: AdminIcon(AdminIconKind.imageOff, size: 16, color: p.textMuted),
                    ),
                  )
                : Container(
                    width: 48,
                    height: 68,
                    color: p.surfaceElevated,
                    alignment: Alignment.center,
                    child: AdminIcon(AdminIconKind.imageOff, size: 16, color: p.textMuted),
                  ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        a.displayTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: p.textPrimary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: p.brandSoft,
                        borderRadius: BorderRadius.circular(5),
                      ),
                      child: Text(
                        scoreVal,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: p.brand,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  '#${a.id} · ${a.format ?? 'TV'} · ${a.status ?? 'UNKNOWN'}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11, color: p.textMuted),
                ),
                const SizedBox(height: 5),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    if (a.isCustom)
                      const AdminStatusPill(label: 'CUSTOM', color: AdminPalette.indigo),
                    if (missingArt)
                      const AdminStatusPill(label: 'MISSING ART', color: AdminPalette.amber),
                  ],
                ),
              ],
            ),
          ),
          if (canWrite) ...[
            const SizedBox(width: 8),
            IconButton(
              tooltip: 'Edit Metadata, Audio & Continuation',
              icon: AdminIcon(AdminIconKind.edit, size: 16, color: p.textSecondary),
              onPressed: () async {
                final result = await showAniDialog<String>(
                  context: context,
                  builder: (_) => EditAnimeSheet(anime: a),
                );
                if (!mounted) return;
                if (result == 'updated') {
                  AniToast.success(context, 'Updated ${a.displayTitle}');
                } else if (result == 'deleted') {
                  AniToast.success(context, 'Deleted ${a.displayTitle}');
                }
              },
            ),
          ],
        ],
      ),
    );
  }
}
