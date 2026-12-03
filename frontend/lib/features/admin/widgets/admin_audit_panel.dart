import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:anitrack/features/admin/providers/admin_provider.dart';
import 'package:anitrack/features/admin/widgets/admin_icons.dart';
import 'package:anitrack/features/admin/widgets/admin_ui.dart';
import 'package:anitrack/shared/widgets/error_state.dart';
import 'package:anitrack/shared/widgets/loading_shimmer.dart';

enum _AuditTab { auditTrail, serverLogs }

class AdminAuditPanel extends ConsumerStatefulWidget {
  const AdminAuditPanel({super.key});

  @override
  ConsumerState<AdminAuditPanel> createState() => _AdminAuditPanelState();
}

class _AdminAuditPanelState extends ConsumerState<AdminAuditPanel> {
  _AuditTab _tab = _AuditTab.auditTrail;
  String _logLevel = 'ALL';
  String _logType = 'app';
  final TextEditingController _logSearchCtrl = TextEditingController();
  String _logSearch = '';

  @override
  void dispose() {
    _logSearchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = AdminPalette.of(context);
    final auditAsync = ref.watch(adminAuditLogsProvider);
    final serverLogsAsync = ref.watch(
      adminServerLogsProvider((level: _logLevel, logType: _logType, search: _logSearch)),
    );

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AdminPageHeader(
            title: 'Audit Logs & Server Telemetry',
            subtitle: 'Inspect immutable administrative audit trails and live backend application/error logs.',
            icon: AdminIconKind.audit,
            actions: [
              AdminSubTabBar<_AuditTab>(
                value: _tab,
                items: const [
                  AdminSubTabItem(value: _AuditTab.auditTrail, label: 'Audit Trail', icon: AdminIconKind.audit),
                  AdminSubTabItem(value: _AuditTab.serverLogs, label: 'Server Logs', icon: AdminIconKind.alertTriangle),
                ],
                onChanged: (v) => setState(() => _tab = v),
              ),
              AdminActionButton(
                label: 'Refresh',
                icon: AdminIconKind.refresh,
                onPressed: () {
                  ref.invalidate(adminAuditLogsProvider);
                  ref.invalidate(adminServerLogsProvider);
                },
              ),
            ],
          ),
          const SizedBox(height: 14),

          if (_tab == _AuditTab.auditTrail)
            Expanded(
              child: auditAsync.when(
                loading: () => const ShimmerAdminListSkeleton(),
                error: (e, _) => ErrorStateWidget.fromError(
                  error: e,
                  subject: 'audit trail',
                  compact: true,
                  onRetry: () => ref.invalidate(adminAuditLogsProvider),
                ),
                data: (audits) {
                  if (audits.isEmpty) {
                    return const SingleChildScrollView(
                      child: AdminEmptyState(
                        icon: AdminIconKind.audit,
                        title: 'No Audit Records Yet',
                        message: 'Administrative actions will be recorded here automatically.',
                      ),
                    );
                  }
                  return ListView.separated(
                    itemCount: audits.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (_, idx) {
                      final a = audits[idx];
                      return AdminCard(
                        padding: const EdgeInsets.all(12),
                        child: Row(
                          children: [
                            AdminStatusPill(label: a.action, color: p.brand),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    a.summary,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: p.textPrimary),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    '${a.actorUsername} · ${a.targetType}#${a.targetId ?? ''} · ${a.createdAt}',
                                    style: TextStyle(fontSize: 11, color: p.textMuted),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  );
                },
              ),
            )
          else
            Expanded(
              child: Column(
                children: [
                  AdminCard(
                    padding: const EdgeInsets.all(12),
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        AdminSubTabBar<String>(
                          value: _logType,
                          items: const [
                            AdminSubTabItem(value: 'app', label: 'app.log'),
                            AdminSubTabItem(value: 'error', label: 'error.log'),
                          ],
                          onChanged: (v) => setState(() => _logType = v),
                        ),
                        AdminSubTabBar<String>(
                          value: _logLevel,
                          items: const [
                            AdminSubTabItem(value: 'ALL', label: 'ALL'),
                            AdminSubTabItem(value: 'INFO', label: 'INFO'),
                            AdminSubTabItem(value: 'WARNING', label: 'WARN'),
                            AdminSubTabItem(value: 'ERROR', label: 'ERROR'),
                          ],
                          onChanged: (v) => setState(() => _logLevel = v),
                        ),
                        SizedBox(
                          width: 240,
                          child: AdminSearchInput(
                            controller: _logSearchCtrl,
                            hintText: 'Filter log message...',
                            onSubmitted: (v) => setState(() => _logSearch = v.trim()),
                            onClear: () => setState(() => _logSearch = ''),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  Expanded(
                    child: serverLogsAsync.when(
                      loading: () => const ShimmerAdminListSkeleton(),
                      error: (e, _) => ErrorStateWidget.fromError(
                        error: e,
                        subject: 'server logs',
                        compact: true,
                        onRetry: () => ref.invalidate(adminServerLogsProvider),
                      ),
                      data: (logs) {
                        if (logs.isEmpty) {
                          return const SingleChildScrollView(
                            child: AdminEmptyState(
                              icon: AdminIconKind.audit,
                              title: 'No Log Entries Match Filter',
                              message: 'Try clearing search or switching log stream.',
                            ),
                          );
                        }
                        return ListView.separated(
                          itemCount: logs.length,
                          separatorBuilder: (_, _) => const SizedBox(height: 6),
                          itemBuilder: (_, idx) {
                            final l = logs[idx];
                            final color = switch (l.level.toUpperCase()) {
                              'ERROR' || 'CRITICAL' => AdminPalette.rose,
                              'WARNING' => AdminPalette.amber,
                              _ => AdminPalette.sky,
                            };
                            return AdminCard(
                              padding: const EdgeInsets.all(10),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      AdminStatusPill(label: l.level, color: color),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          '${l.logger} · ${l.timestamp}',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(fontSize: 11, fontFamily: 'monospace', color: p.textMuted),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 5),
                                  Text(
                                    l.message,
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontFamily: 'monospace',
                                      color: p.textPrimary,
                                    ),
                                  ),
                                  if (l.traceback != null && l.traceback!.isNotEmpty) ...[
                                    const SizedBox(height: 6),
                                    Container(
                                      width: double.infinity,
                                      padding: const EdgeInsets.all(8),
                                      decoration: BoxDecoration(
                                        color: AdminPalette.rose.withValues(alpha: 0.08),
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Text(
                                        l.traceback!,
                                        maxLines: 6,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 11,
                                          fontFamily: 'monospace',
                                          color: AdminPalette.rose,
                                        ),
                                      ),
                                    ),
                                  ],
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
            ),
        ],
      ),
    );
  }
}
