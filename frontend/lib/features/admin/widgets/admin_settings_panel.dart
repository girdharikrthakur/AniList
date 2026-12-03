import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:anitrack/features/admin/providers/admin_provider.dart';
import 'package:anitrack/features/admin/widgets/admin_icons.dart';
import 'package:anitrack/features/admin/widgets/admin_ui.dart';
import 'package:anitrack/features/auth/models/user_model.dart';
import 'package:anitrack/shared/design_system/design_system.dart';
import 'package:anitrack/shared/widgets/error_state.dart';
import 'package:anitrack/shared/widgets/loading_shimmer.dart';

enum _SettingsTab { flags, infrastructure, broadcast }

class AdminSettingsPanel extends ConsumerStatefulWidget {
  final UserModel currentUser;

  const AdminSettingsPanel({super.key, required this.currentUser});

  @override
  ConsumerState<AdminSettingsPanel> createState() => _AdminSettingsPanelState();
}

class _AdminSettingsPanelState extends ConsumerState<AdminSettingsPanel> {
  _SettingsTab _tab = _SettingsTab.flags;
  String _category = 'all';
  final TextEditingController _searchCtrl = TextEditingController();
  String _search = '';

  // Broadcast form state
  String _broadcastCat = 'system';
  final TextEditingController _broadcastTitleCtrl = TextEditingController();
  final TextEditingController _broadcastBodyCtrl = TextEditingController();
  bool _sendingBroadcast = false;

  @override
  void dispose() {
    _searchCtrl.dispose();
    _broadcastTitleCtrl.dispose();
    _broadcastBodyCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = AdminPalette.of(context);
    final canEdit = widget.currentUser.isSuperAdmin;
    final settingsAsync = ref.watch(adminSettingsProvider);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AdminPageHeader(
            title: 'System Settings & Feature Flags',
            subtitle: 'Control live module toggles, storage/Redis telemetry, and global broadcast notifications.',
            icon: AdminIconKind.settings,
            actions: [
              AdminSubTabBar<_SettingsTab>(
                value: _tab,
                items: const [
                  AdminSubTabItem(value: _SettingsTab.flags, label: 'Feature Flags', icon: AdminIconKind.sliders),
                  AdminSubTabItem(value: _SettingsTab.infrastructure, label: 'Storage & Cache', icon: AdminIconKind.database),
                  AdminSubTabItem(value: _SettingsTab.broadcast, label: 'Broadcasts', icon: AdminIconKind.zap),
                ],
                onChanged: (v) => setState(() => _tab = v),
              ),
            ],
          ),
          const SizedBox(height: 14),

          if (_tab == _SettingsTab.flags) ...[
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
                          hintText: 'Search runtime feature flags...',
                          onChanged: (v) => setState(() => _search = v.toLowerCase().trim()),
                          onClear: () => setState(() => _search = ''),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: const [
                        ('all', 'All'),
                        ('core', 'Core System'),
                        ('pages', 'App Pages'),
                        ('discover_sections', 'Discover Sections'),
                        ('detail_features', 'Detail Features'),
                        ('notifications', 'Notifications'),
                      ].map((f) {
                        final active = _category == f.$1;
                        return Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: InkWell(
                            onTap: () => setState(() => _category = f.$1),
                            borderRadius: BorderRadius.circular(8),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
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

            settingsAsync.when(
              loading: () => const ShimmerAdminListSkeleton(itemCount: 5, shrinkWrap: true, padding: EdgeInsets.zero),
              error: (e, _) => ErrorStateWidget.fromError(
                error: e,
                subject: 'feature flags',
                compact: true,
                onRetry: () => ref.invalidate(adminSettingsProvider),
              ),
              data: (allSettings) {
                final filtered = allSettings.where((s) {
                  final matchCat = _category == 'all' || s.category == _category;
                  final matchQ = _search.isEmpty ||
                      s.key.toLowerCase().contains(_search) ||
                      (s.description?.toLowerCase().contains(_search) ?? false);
                  return matchCat && matchQ;
                }).toList();

                if (filtered.isEmpty) {
                  return const AdminEmptyState(
                    icon: AdminIconKind.sliders,
                    title: 'No Flags Match Filter',
                    message: 'Try clearing the search query or selecting All categories.',
                  );
                }

                final mvpSetting = allSettings.where((s) => s.key == 'mvp_mode').firstOrNull;
                final isMvpEnabled = mvpSetting?.value == true;

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (mvpSetting != null) ...[
                      AdminCard(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        borderColor: isMvpEnabled ? AdminPalette.emerald.withValues(alpha: 0.45) : p.brandBorder,
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 4,
                                    crossAxisAlignment: WrapCrossAlignment.center,
                                    children: [
                                      AdminStatusPill(
                                        label: isMvpEnabled ? 'MVP FOCUS ON' : 'FULL SUITE',
                                        color: isMvpEnabled ? AdminPalette.emerald : AdminPalette.indigo,
                                      ),
                                      Text(
                                        'MVP Focus Mode',
                                        style: TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w700,
                                          color: p.textPrimary,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'Hide Feed, Social, Tournaments, Tier List, Watch Party, and experimental extras while keeping AniList Sync, Search, Schedule, Audio, and Continuation active.',
                                    style: TextStyle(fontSize: 11.5, color: p.textMuted),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 12),
                            Switch(
                              value: isMvpEnabled,
                              onChanged: canEdit
                                  ? (val) async {
                                      final ok = await ref
                                          .read(adminActionsProvider.notifier)
                                          .updateSetting('mvp_mode', val);
                                      if (!context.mounted) return;
                                      if (ok) {
                                        AniToast.success(
                                          context,
                                          val
                                              ? 'Enabled MVP Focus Mode'
                                              : 'Disabled MVP Focus Mode',
                                        );
                                      } else {
                                        AniToast.error(context, 'Failed to update MVP Mode');
                                      }
                                    }
                                  : null,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                    SizedBox(
                      width: double.infinity,
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            'Showing ${filtered.length} flags (${filtered.where((s) => s.value == true).length} enabled)',
                            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: p.textMuted),
                          ),
                          if (canEdit)
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                AdminActionButton(
                                  label: 'Enable Visible',
                                  icon: AdminIconKind.checkCircle,
                                  iconColor: AdminPalette.emerald,
                                  onPressed: () async {
                                    final map = <String, dynamic>{
                                      for (final f in filtered)
                                        if (f.value is bool) f.key: true,
                                    };
                                    if (map.isEmpty) return;
                                    final ok = await ref.read(adminActionsProvider.notifier).bulkUpdateSettings(map);
                                    if (!context.mounted) return;
                                    if (ok) {
                                      AniToast.success(context, 'Enabled ${map.length} flags');
                                    } else {
                                      AniToast.error(context, 'Bulk update failed');
                                    }
                                  },
                                ),
                                AdminActionButton(
                                  label: 'Disable Visible',
                                  icon: AdminIconKind.xCircle,
                                  isDestructive: true,
                                  onPressed: () async {
                                    final map = <String, dynamic>{
                                      for (final f in filtered)
                                        if (f.value is bool && f.key != 'maintenance_mode') f.key: false,
                                    };
                                    if (map.isEmpty) return;
                                    final ok = await ref.read(adminActionsProvider.notifier).bulkUpdateSettings(map);
                                    if (!context.mounted) return;
                                    if (ok) {
                                      AniToast.success(context, 'Disabled ${map.length} flags');
                                    } else {
                                      AniToast.error(context, 'Bulk update failed');
                                    }
                                  },
                                ),
                              ],
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    ListView.separated(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: filtered.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (_, idx) {
                        final item = filtered[idx];
                        final isBool = item.value is bool;
                        final isEnabled = item.value == true;
                        final catColor = switch (item.category) {
                          'pages' => AdminPalette.indigo,
                          'discover_sections' => AdminPalette.emerald,
                          'detail_features' => AdminPalette.amber,
                          _ => p.brand,
                        };
                        return AdminCard(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                          borderColor: isEnabled ? catColor.withValues(alpha: 0.35) : null,
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Wrap(
                                      spacing: 8,
                                      runSpacing: 4,
                                      crossAxisAlignment: WrapCrossAlignment.center,
                                      children: [
                                        AdminStatusPill(
                                          label: item.category.toUpperCase().replaceAll('_', ' '),
                                          color: catColor,
                                        ),
                                        Text(
                                          item.key,
                                          style: TextStyle(
                                            fontSize: 12.5,
                                            fontFamily: 'monospace',
                                            fontWeight: FontWeight.w600,
                                            color: p.textPrimary,
                                          ),
                                        ),
                                      ],
                                    ),
                                    if (item.description != null && item.description!.isNotEmpty) ...[
                                      const SizedBox(height: 5),
                                      Text(
                                        item.description!,
                                        style: TextStyle(fontSize: 11.5, color: p.textMuted),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                              const SizedBox(width: 10),
                              if (isBool)
                                Switch.adaptive(
                                  value: isEnabled,
                                  activeTrackColor: catColor.withValues(alpha: 0.45),
                                  activeThumbColor: catColor,
                                  onChanged: canEdit
                                      ? (val) async {
                                          final ok = await ref
                                              .read(adminActionsProvider.notifier)
                                              .updateSetting(item.key, val);
                                          if (!context.mounted) return;
                                          if (ok) {
                                            AniToast.success(context, '${item.key} turned ${val ? 'ON' : 'OFF'}');
                                          } else {
                                            AniToast.error(context, 'Setting change denied');
                                          }
                                        }
                                      : null,
                                )
                              else
                                Text(
                                  item.value.toString(),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: p.brand),
                                ),
                            ],
                          ),
                        );
                      },
                    ),
                  ],
                );
              },
            ),
          ] else if (_tab == _SettingsTab.infrastructure) ...[
            _InfrastructureStatsSection(),
          ] else ...[
            _BroadcastNotificationSection(
              canEdit: canEdit,
              category: _broadcastCat,
              onCategoryChanged: (v) => setState(() => _broadcastCat = v),
              titleCtrl: _broadcastTitleCtrl,
              bodyCtrl: _broadcastBodyCtrl,
              sending: _sendingBroadcast,
              onSend: () async {
                if (_broadcastTitleCtrl.text.trim().isEmpty || _broadcastBodyCtrl.text.trim().isEmpty) {
                  AniToast.warning(context, 'Enter a title and message body');
                  return;
                }
                setState(() => _sendingBroadcast = true);
                final ok = await ref.read(adminActionsProvider.notifier).broadcastNotification({
                  'category': _broadcastCat,
                  'title': _broadcastTitleCtrl.text.trim(),
                  'body': _broadcastBodyCtrl.text.trim(),
                });
                if (!context.mounted) return;
                setState(() => _sendingBroadcast = false);
                if (ok) {
                  _broadcastTitleCtrl.clear();
                  _broadcastBodyCtrl.clear();
                  AniToast.success(context, 'Broadcast queued for all active devices');
                } else {
                  AniToast.error(context, 'Broadcast failed');
                }
              },
              onDispatchNow: () async {
                final ok = await ref.read(adminActionsProvider.notifier).dispatchNotificationsNow();
                if (!context.mounted) return;
                if (ok) {
                  AniToast.success(context, 'Dispatched pending notification queues');
                } else {
                  AniToast.error(context, 'Dispatch failed');
                }
              },
            ),
          ],
        ],
      ),
    );
  }
}

class _InfrastructureStatsSection extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = AdminPalette.of(context);
    final storageAsync = ref.watch(adminStorageStatsProvider);
    final redisAsync = ref.watch(adminRedisStatsProvider);

    return Column(
      children: [
        storageAsync.when(
          loading: () => const ShimmerAdminListSkeleton(itemCount: 2, shrinkWrap: true, padding: EdgeInsets.zero),
          error: (e, _) => ErrorStateWidget.fromError(
            error: e,
            subject: 'storage stats',
            compact: true,
            onRetry: () => ref.invalidate(adminStorageStatsProvider),
          ),
          data: (s) => AdminCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const AdminIcon(AdminIconKind.database, size: 16, color: AdminPalette.sky),
                    const SizedBox(width: 8),
                    Text(
                      'Media & Object Storage Mirror',
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: p.textPrimary),
                    ),
                    const Spacer(),
                    AdminStatusPill(
                      label: '${s['active_provider'] ?? 'local'}'.toUpperCase(),
                      color: s['caching_enabled'] == true ? AdminPalette.emerald : AdminPalette.amber,
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  children: [
                    AdminStatusPill(label: 'Total Anime: ${s['total_anime'] ?? 0}', color: p.brand),
                    AdminStatusPill(label: 'Cached Covers: ${s['cached_covers'] ?? 0}', color: AdminPalette.emerald),
                    AdminStatusPill(label: 'Cached Banners: ${s['cached_banners'] ?? 0}', color: AdminPalette.sky),
                    AdminStatusPill(label: 'Uncached: ${s['uncached_anime'] ?? 0}', color: AdminPalette.amber),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        redisAsync.when(
          loading: () => const ShimmerAdminListSkeleton(itemCount: 2, shrinkWrap: true, padding: EdgeInsets.zero),
          error: (e, _) => ErrorStateWidget.fromError(
            error: e,
            subject: 'Redis cache stats',
            compact: true,
            onRetry: () => ref.invalidate(adminRedisStatsProvider),
          ),
          data: (r) => AdminCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const AdminIcon(AdminIconKind.zap, size: 16, color: AdminPalette.orangeBright),
                    const SizedBox(width: 8),
                    Text(
                      'Redis Distributed Cache',
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: p.textPrimary),
                    ),
                    const Spacer(),
                    AdminStatusPill(
                      label: r['connected'] == true ? 'CONNECTED' : 'FALLBACK',
                      color: r['connected'] == true ? AdminPalette.emerald : AdminPalette.amber,
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  children: [
                    AdminStatusPill(label: 'Engine: ${r['engine'] ?? 'memory'}', color: AdminPalette.indigo),
                    AdminStatusPill(label: 'Keys: ${r['total_keys'] ?? 0}', color: AdminPalette.sky),
                    AdminStatusPill(label: 'Hit Ratio: ${r['hit_ratio_percent'] ?? 0}%', color: AdminPalette.emerald),
                    if (r['used_memory_human'] != null)
                      AdminStatusPill(label: 'Memory: ${r['used_memory_human']}', color: p.brand),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _BroadcastNotificationSection extends ConsumerWidget {
  final bool canEdit;
  final String category;
  final ValueChanged<String> onCategoryChanged;
  final TextEditingController titleCtrl;
  final TextEditingController bodyCtrl;
  final bool sending;
  final VoidCallback onSend;
  final VoidCallback onDispatchNow;

  const _BroadcastNotificationSection({
    required this.canEdit,
    required this.category,
    required this.onCategoryChanged,
    required this.titleCtrl,
    required this.bodyCtrl,
    required this.sending,
    required this.onSend,
    required this.onDispatchNow,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = AdminPalette.of(context);
    final statsAsync = ref.watch(adminNotificationStatsProvider);

    return Column(
      children: [
        statsAsync.when(
          loading: () => const SizedBox.shrink(),
          error: (_, _) => const SizedBox.shrink(),
          data: (stats) => Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: AdminCard(
              child: Wrap(
                spacing: 10,
                runSpacing: 8,
                children: [
                  AdminStatusPill(label: 'Total Sent: ${stats['total_notifications'] ?? 0}', color: AdminPalette.sky),
                  AdminStatusPill(label: 'Unread: ${stats['unread_notifications'] ?? 0}', color: AdminPalette.amber),
                  AdminStatusPill(
                    label: 'Active Subscriptions: ${stats['active_subscriptions'] ?? 0}',
                    color: AdminPalette.emerald,
                  ),
                ],
              ),
            ),
          ),
        ),
        AdminCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Global Push & In-App Notification Broadcast',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: p.textPrimary),
              ),
              const SizedBox(height: 12),
              AniDropdownFormField<String>(
                value: category,
                label: 'Notification Category',
                items: const [
                  AniDropdownItem(value: 'system', label: 'System Announcement'),
                  AniDropdownItem(value: 'blog_news', label: 'Editorial / News'),
                  AniDropdownItem(value: 'watchlist_airing', label: 'Airing Alert'),
                ],
                onChanged: onCategoryChanged,
              ),
              const SizedBox(height: 10),
              TextField(
                controller: titleCtrl,
                decoration: const InputDecoration(labelText: 'Broadcast Title *', isDense: true),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: bodyCtrl,
                maxLines: 3,
                decoration: const InputDecoration(labelText: 'Message Body *', isDense: true),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  AdminActionButton(
                    label: sending ? 'Sending...' : 'Send Broadcast',
                    icon: AdminIconKind.zap,
                    isPrimary: true,
                    isLoading: sending,
                    onPressed: canEdit && !sending ? onSend : null,
                  ),
                  AdminActionButton(
                    label: 'Dispatch Queues Now',
                    icon: AdminIconKind.play,
                    onPressed: canEdit ? onDispatchNow : null,
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}
