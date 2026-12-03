import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/features/admin/providers/admin_provider.dart';
import 'package:anitrack/features/admin/widgets/admin_icons.dart';
import 'package:anitrack/features/admin/widgets/admin_ui.dart';
import 'package:anitrack/features/auth/models/user_model.dart';
import 'package:anitrack/shared/design_system/design_system.dart';
import 'package:anitrack/shared/widgets/error_state.dart';
import 'package:anitrack/shared/widgets/loading_shimmer.dart';

enum _SyncSubTab { sources, jobs, backups }

class AdminSyncPanel extends ConsumerStatefulWidget {
  final UserModel currentUser;

  const AdminSyncPanel({super.key, required this.currentUser});

  @override
  ConsumerState<AdminSyncPanel> createState() => _AdminSyncPanelState();
}

class _AdminSyncPanelState extends ConsumerState<AdminSyncPanel> {
  _SyncSubTab _tab = _SyncSubTab.sources;

  @override
  Widget build(BuildContext context) {
    final p = AdminPalette.of(context);
    final canSync = widget.currentUser.canManageCatalog;
    final sourcesAsync = ref.watch(adminSourcesHealthProvider);
    final sourceLogsAsync = ref.watch(adminSourceLogsProvider);
    final syncLogsAsync = ref.watch(syncLogsProvider);
    final backupsAsync = ref.watch(adminBackupsProvider);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AdminPageHeader(
            title: 'Sync, Upstream Telemetry & Backups',
            subtitle: 'Monitor external provider circuit breakers, trigger catalog sync workers, and manage DB snapshots.',
            icon: AdminIconKind.sync,
            actions: [
              AdminActionButton(
                label: 'Refresh',
                icon: AdminIconKind.refresh,
                onPressed: () {
                  ref.invalidate(adminSourcesHealthProvider);
                  ref.invalidate(adminSourceLogsProvider);
                  ref.invalidate(syncLogsProvider);
                  ref.invalidate(adminBackupsProvider);
                },
              ),
              if (canSync && _tab == _SyncSubTab.backups)
                AdminActionButton(
                  label: 'Create Snapshot',
                  icon: AdminIconKind.database,
                  isPrimary: true,
                  onPressed: () async {
                    final ok = await ref.read(adminActionsProvider.notifier).createManagedBackup();
                    if (!context.mounted) return;
                    if (ok) {
                      AniToast.success(context, 'Created database snapshot');
                    } else {
                      AniToast.error(context, 'Failed to create snapshot');
                    }
                  },
                ),
            ],
          ),
          const SizedBox(height: 14),
          AdminSubTabBar<_SyncSubTab>(
            value: _tab,
            items: const [
              AdminSubTabItem(value: _SyncSubTab.sources, label: 'Upstream Sources', icon: AdminIconKind.activity),
              AdminSubTabItem(value: _SyncSubTab.jobs, label: 'Sync Workers', icon: AdminIconKind.sync),
              AdminSubTabItem(value: _SyncSubTab.backups, label: 'Managed Backups', icon: AdminIconKind.database),
            ],
            onChanged: (v) => setState(() => _tab = v),
          ),
          const SizedBox(height: 16),

          if (_tab == _SyncSubTab.sources) ...[
            sourcesAsync.when(
              loading: () => const ShimmerAdminListSkeleton(itemCount: 3, shrinkWrap: true, padding: EdgeInsets.zero),
              error: (e, _) => ErrorStateWidget.fromError(
                error: e,
                subject: 'upstream source health',
                compact: true,
                onRetry: () => ref.invalidate(adminSourcesHealthProvider),
              ),
              data: (sources) => LayoutBuilder(
                builder: (context, constraints) {
                  final cols = constraints.maxWidth >= 960
                      ? 3
                      : constraints.maxWidth >= 600
                          ? 2
                          : 1;
                  const gap = 10.0;
                  final cardW = (constraints.maxWidth - gap * (cols - 1)) / cols;
                  return Wrap(
                    spacing: gap,
                    runSpacing: gap,
                    children: sources.map((s) {
                      final color = s.isOpen
                          ? AdminPalette.rose
                          : s.status == 'DEGRADED'
                              ? AdminPalette.amber
                              : AdminPalette.emerald;
                      return SizedBox(
                        width: cardW,
                        child: AdminCard(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      s.label.isNotEmpty ? s.label : s.name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: p.textPrimary),
                                    ),
                                  ),
                                  AdminStatusPill(label: s.status, color: color),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Text(
                                'Success: ${s.recentSuccessRate.toStringAsFixed(1)}% · Calls: ${s.recentTotalCalls} · Errors: ${s.recentErrorCount}',
                                style: TextStyle(fontSize: 11.5, color: p.textMuted),
                              ),
                              if (s.avgLatencyMs != null) ...[
                                const SizedBox(height: 3),
                                Text(
                                  'Avg Latency: ${s.avgLatencyMs!.toStringAsFixed(0)} ms',
                                  style: TextStyle(fontSize: 11.5, fontFamily: 'monospace', color: p.textSecondary),
                                ),
                              ],
                              if (s.isOpen && canSync) ...[
                                const SizedBox(height: 10),
                                AdminActionButton(
                                  label: 'Reset Breaker',
                                  icon: AdminIconKind.refresh,
                                  onPressed: () async {
                                    final ok = await ref
                                        .read(adminActionsProvider.notifier)
                                        .resetSourceBreaker(s.name);
                                    if (!context.mounted) return;
                                    if (ok) {
                                      AniToast.success(context, 'Reset breaker for ${s.name}');
                                    } else {
                                      AniToast.error(context, 'Reset failed');
                                    }
                                  },
                                ),
                              ],
                            ],
                          ),
                        ),
                      );
                    }).toList(),
                  );
                },
              ),
            ),
            const SizedBox(height: 16),
            AdminCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Recent Upstream Source Logs',
                    style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: p.textPrimary),
                  ),
                  const SizedBox(height: 10),
                  sourceLogsAsync.when(
                    loading: () => const ShimmerAdminListSkeleton(itemCount: 4, shrinkWrap: true, padding: EdgeInsets.zero),
                    error: (e, _) => ErrorStateWidget.fromError(
                      error: e,
                      subject: 'source logs',
                      compact: true,
                      onRetry: () => ref.invalidate(adminSourceLogsProvider),
                    ),
                    data: (logs) {
                      if (logs.isEmpty) {
                        return Text('No upstream call logs yet.', style: TextStyle(fontSize: 12, color: p.textMuted));
                      }
                      return ListView.separated(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: logs.length,
                        separatorBuilder: (_, _) => Divider(height: 1, color: p.border),
                        itemBuilder: (_, idx) {
                          final l = logs[idx];
                          final ok = l.status == 'SUCCESS';
                          return Padding(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            child: Row(
                              children: [
                                AdminStatusPill(
                                  label: l.source.toUpperCase(),
                                  color: AdminPalette.indigo,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    '${l.action}${l.itemIdentifier != null ? ' (${l.itemIdentifier})' : ''}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(fontSize: 12, color: p.textPrimary),
                                  ),
                                ),
                                if (l.latencyMs != null)
                                  Text(
                                    '${l.latencyMs}ms  ',
                                    style: TextStyle(fontSize: 11, fontFamily: 'monospace', color: p.textMuted),
                                  ),
                                AdminStatusPill(
                                  label: l.status,
                                  color: ok ? AdminPalette.emerald : AdminPalette.rose,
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
          ] else if (_tab == _SyncSubTab.jobs) ...[
            if (canSync) ...[
              AdminCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Targeted Sync Workers',
                      style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: p.textPrimary),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        ...'all trending airing metadata'.split(' ').map((job) {
                          return AdminActionButton(
                            label: 'Sync: $job',
                            icon: AdminIconKind.play,
                            isPrimary: job == 'all',
                            onPressed: () async {
                              final confirmed = await AniDialog.confirm(
                                context: context,
                                icon: Symbols.sync,
                                title: 'Trigger Sync ($job)',
                                message: 'Start background sync job "$job" now?',
                                confirmLabel: 'Start Sync',
                              );
                              if (!confirmed || !context.mounted) return;
                              final ok = await ref.read(adminActionsProvider.notifier).triggerSync(job: job);
                              if (!context.mounted) return;
                              if (ok) {
                                AniToast.success(context, 'Sync ($job) started');
                              } else {
                                AniToast.error(context, 'Sync failed');
                              }
                            },
                          );
                        }),
                        AdminActionButton(
                          label: 'Sync Micro-Trope Taxonomy',
                          icon: AdminIconKind.sliders,
                          iconColor: AdminPalette.emerald,
                          onPressed: () async {
                            final synced = await ref
                                .read(adminActionsProvider.notifier)
                                .syncMicroTropeTaxonomy();
                            if (!context.mounted) return;
                            if (synced != null) {
                              AniToast.success(
                                context,
                                'Synced $synced AniList micro-trope definitions',
                              );
                            } else {
                              AniToast.error(
                                context,
                                ref.read(adminActionsProvider.notifier).lastError ??
                                    'Taxonomy sync failed',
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
            syncLogsAsync.when(
              loading: () => const ShimmerAdminListSkeleton(itemCount: 4, shrinkWrap: true, padding: EdgeInsets.zero),
              error: (e, _) => ErrorStateWidget.fromError(
                error: e,
                subject: 'sync logs',
                compact: true,
                onRetry: () => ref.invalidate(syncLogsProvider),
              ),
              data: (logs) => AdminCard(
                child: logs.isEmpty
                    ? Text('No sync worker runs recorded.', style: TextStyle(fontSize: 12, color: p.textMuted))
                    : ListView.separated(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: logs.length,
                        separatorBuilder: (_, _) => Divider(height: 1, color: p.border),
                        itemBuilder: (_, idx) {
                          final l = logs[idx];
                          final ok = l.status.toUpperCase() == 'COMPLETED' || l.status.toUpperCase() == 'SUCCESS';
                          return Padding(
                            padding: const EdgeInsets.symmetric(vertical: 9),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        '${l.jobName} · ${l.itemsSynced} items',
                                        style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: p.textPrimary),
                                      ),
                                      Text(
                                        l.errorMsg ?? l.startedAt,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(fontSize: 11, color: p.textMuted),
                                      ),
                                    ],
                                  ),
                                ),
                                AdminStatusPill(
                                  label: l.status,
                                  color: ok ? AdminPalette.emerald : AdminPalette.amber,
                                ),
                              ],
                            ),
                          );
                        },
                      ),
              ),
            ),
          ] else ...[
            backupsAsync.when(
              loading: () => const ShimmerAdminListSkeleton(itemCount: 4, shrinkWrap: true, padding: EdgeInsets.zero),
              error: (e, _) => ErrorStateWidget.fromError(
                error: e,
                subject: 'managed backups',
                compact: true,
                onRetry: () => ref.invalidate(adminBackupsProvider),
              ),
              data: (backups) {
                if (backups.isEmpty) {
                  return const AdminEmptyState(
                    icon: AdminIconKind.database,
                    title: 'No Backup Snapshots',
                    message: 'Create a managed snapshot to store a verified database checkpoint.',
                  );
                }
                return AdminCard(
                  child: ListView.separated(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: backups.length,
                    separatorBuilder: (_, _) => Divider(height: 1, color: p.border),
                    itemBuilder: (_, idx) {
                      final b = backups[idx];
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 9),
                        child: Row(
                          children: [
                            const AdminIcon(AdminIconKind.database, size: 16, color: AdminPalette.sky),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    b.filename,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontFamily: 'monospace',
                                      fontWeight: FontWeight.w600,
                                      color: p.textPrimary,
                                    ),
                                  ),
                                  Text(
                                    '${b.sizeMb.toStringAsFixed(2)} MB · ${b.createdAt}',
                                    style: TextStyle(fontSize: 11, color: p.textMuted),
                                  ),
                                ],
                              ),
                            ),
                            if (b.integrity != null)
                              AdminStatusPill(
                                label: b.integrity!.toUpperCase(),
                                color: AdminPalette.emerald,
                              ),
                          ],
                        ),
                      );
                    },
                  ),
                );
              },
            ),
          ],
        ],
      ),
    );
  }
}
