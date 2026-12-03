import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:anitrack/features/admin/providers/admin_provider.dart';
import 'package:anitrack/features/admin/widgets/admin_icons.dart';
import 'package:anitrack/features/admin/widgets/admin_ui.dart';
import 'package:anitrack/shared/design_system/design_system.dart';
import 'package:anitrack/shared/widgets/error_state.dart';
import 'package:anitrack/shared/widgets/loading_shimmer.dart';

enum _ApiTelemetryTab { endpoints, queries }

class AdminApiTelemetryPanel extends ConsumerStatefulWidget {
  final VoidCallback onOpenSecurity;

  const AdminApiTelemetryPanel({super.key, required this.onOpenSecurity});

  @override
  ConsumerState<AdminApiTelemetryPanel> createState() => _AdminApiTelemetryPanelState();
}

class _AdminApiTelemetryPanelState extends ConsumerState<AdminApiTelemetryPanel> {
  _ApiTelemetryTab _tab = _ApiTelemetryTab.endpoints;
  final TextEditingController _searchCtrl = TextEditingController();
  String _search = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Color _healthColor(String status) {
    return switch (status) {
      'CRITICAL' => AdminPalette.rose,
      'DEGRADED' => AdminPalette.amber,
      'SLOW' => AdminPalette.orangeBright,
      _ => AdminPalette.emerald,
    };
  }

  @override
  Widget build(BuildContext context) {
    final p = AdminPalette.of(context);
    final endpointsAsync = ref.watch(adminApiEndpointsProvider);
    final queriesAsync = ref.watch(adminApiQueriesProvider(_search));

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AdminPageHeader(
            title: 'API Gateway Telemetry',
            subtitle: 'Real-time endpoint latency percentiles (p95/p99), error ratios, and live query inspection.',
            icon: AdminIconKind.activity,
            actions: [
              AdminSubTabBar<_ApiTelemetryTab>(
                value: _tab,
                items: const [
                  AdminSubTabItem(value: _ApiTelemetryTab.endpoints, label: 'Endpoint Catalog', icon: AdminIconKind.server),
                  AdminSubTabItem(value: _ApiTelemetryTab.queries, label: 'Query Logs', icon: AdminIconKind.activity),
                ],
                onChanged: (v) => setState(() => _tab = v),
              ),
              AdminActionButton(
                label: 'Security Flow',
                icon: AdminIconKind.shield,
                onPressed: widget.onOpenSecurity,
              ),
              AdminActionButton(
                label: 'Refresh',
                icon: AdminIconKind.refresh,
                onPressed: () {
                  ref.invalidate(adminApiEndpointsProvider);
                  ref.invalidate(adminApiQueriesProvider);
                },
              ),
            ],
          ),
          const SizedBox(height: 14),

          if (_tab == _ApiTelemetryTab.endpoints)
            Expanded(
              child: endpointsAsync.when(
                loading: () => const ShimmerAdminListSkeleton(),
                error: (e, _) => ErrorStateWidget.fromError(
                  error: e,
                  subject: 'API telemetry',
                  compact: true,
                  onRetry: () => ref.invalidate(adminApiEndpointsProvider),
                ),
                data: (catalog) => Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final cols = constraints.maxWidth >= 700 ? 4 : 2;
                        const gap = 10.0;
                        final cardW = (constraints.maxWidth - gap * (cols - 1)) / cols;
                        return Wrap(
                          spacing: gap,
                          runSpacing: gap,
                          children: [
                            SizedBox(
                              width: cardW,
                              child: AdminKpiCard(
                                label: 'Endpoints Tracked',
                                value: '${catalog.totalEndpoints}',
                                subtitle: '${catalog.healthyEndpoints} healthy',
                                icon: AdminIconKind.server,
                                accentColor: AdminPalette.sky,
                              ),
                            ),
                            SizedBox(
                              width: cardW,
                              child: AdminKpiCard(
                                label: '24h Queries',
                                value: '${catalog.totalQueries24h}',
                                subtitle: 'Total gateway traffic',
                                icon: AdminIconKind.activity,
                                accentColor: AdminPalette.orangeBright,
                              ),
                            ),
                            SizedBox(
                              width: cardW,
                              child: AdminKpiCard(
                                label: 'Avg System Latency',
                                value: '${catalog.avgSystemLatencyMs.toStringAsFixed(1)}ms',
                                subtitle: 'Mean handler duration',
                                icon: AdminIconKind.clock,
                                accentColor: AdminPalette.emerald,
                              ),
                            ),
                            SizedBox(
                              width: cardW,
                              child: AdminKpiCard(
                                label: 'Healthy Ratio',
                                value: catalog.totalEndpoints == 0
                                    ? '100%'
                                    : '${((catalog.healthyEndpoints / catalog.totalEndpoints) * 100).round()}%',
                                subtitle: 'SLO compliance',
                                icon: AdminIconKind.checkCircle,
                                accentColor: AdminPalette.indigo,
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                    const SizedBox(height: 12),
                    Expanded(
                      child: ListView.separated(
                        itemCount: catalog.endpoints.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 8),
                        itemBuilder: (_, idx) {
                          final ep = catalog.endpoints[idx];
                          return AdminCard(
                            padding: const EdgeInsets.all(12),
                            child: Row(
                              children: [
                                AdminStatusPill(label: ep.method, color: AdminPalette.sky),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        ep.endpoint,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          fontFamily: 'monospace',
                                          fontWeight: FontWeight.w600,
                                          color: p.textPrimary,
                                        ),
                                      ),
                                      const SizedBox(height: 3),
                                      Text(
                                        '${ep.domain} · ${ep.totalCalls24h} calls · p95 ${ep.p95LatencyMs.toStringAsFixed(0)}ms · p99 ${ep.p99LatencyMs.toStringAsFixed(0)}ms · err ${ep.errorRate.toStringAsFixed(1)}%',
                                        style: TextStyle(fontSize: 11, color: p.textMuted),
                                      ),
                                    ],
                                  ),
                                ),
                                AdminStatusPill(
                                  label: ep.healthStatus,
                                  color: _healthColor(ep.healthStatus),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            )
          else
            Expanded(
              child: Column(
                children: [
                  AdminCard(
                    padding: const EdgeInsets.all(12),
                    child: Row(
                      children: [
                        Expanded(
                          child: AdminSearchInput(
                            controller: _searchCtrl,
                            hintText: 'Filter query logs by path, IP, or actor...',
                            onSubmitted: (v) => setState(() => _search = v.trim()),
                            onClear: () => setState(() => _search = ''),
                          ),
                        ),
                        const SizedBox(width: 8),
                        AdminActionButton(
                          label: 'Search',
                          icon: AdminIconKind.search,
                          isPrimary: true,
                          onPressed: () => setState(() => _search = _searchCtrl.text.trim()),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  Expanded(
                    child: queriesAsync.when(
                      loading: () => const ShimmerAdminListSkeleton(),
                      error: (e, _) => ErrorStateWidget.fromError(
                        error: e,
                        subject: 'API query logs',
                        compact: true,
                        onRetry: () => ref.invalidate(adminApiQueriesProvider),
                      ),
                      data: (logs) => ListView.separated(
                        itemCount: logs.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 8),
                        itemBuilder: (_, idx) {
                          final q = logs[idx];
                          final statusColor = q.statusCode >= 500
                              ? AdminPalette.rose
                              : q.statusCode >= 400
                                  ? AdminPalette.amber
                                  : AdminPalette.emerald;
                          return AdminCard(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                            borderColor: q.isThreat ? AdminPalette.rose.withValues(alpha: 0.45) : null,
                            child: Row(
                              children: [
                                AdminStatusPill(label: '${q.statusCode}', color: statusColor),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        '${q.method} ${q.path}',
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
                                        '${q.clientIp} · ${q.actor} · ${q.latencyMs.toStringAsFixed(1)}ms · ${q.dataSource}',
                                        style: TextStyle(fontSize: 11, color: p.textMuted),
                                      ),
                                    ],
                                  ),
                                ),
                                if (q.isThreat)
                                  AdminStatusPill(
                                    label: q.threatType ?? 'THREAT',
                                    color: AdminPalette.rose,
                                  ),
                              ],
                            ),
                          );
                        },
                      ),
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

enum _SecurityTab { incidents, actors, quarantined }

class AdminSecurityIncidentsPanel extends ConsumerStatefulWidget {
  const AdminSecurityIncidentsPanel({super.key});

  @override
  ConsumerState<AdminSecurityIncidentsPanel> createState() => _AdminSecurityIncidentsPanelState();
}

class _AdminSecurityIncidentsPanelState extends ConsumerState<AdminSecurityIncidentsPanel> {
  _SecurityTab _tab = _SecurityTab.incidents;

  Color _sevColor(String sev) {
    return switch (sev.toUpperCase()) {
      'CRITICAL' => AdminPalette.rose,
      'HIGH' => AdminPalette.orangeBright,
      'MEDIUM' => AdminPalette.amber,
      _ => AdminPalette.sky,
    };
  }

  @override
  Widget build(BuildContext context) {
    final p = AdminPalette.of(context);
    final incidentsAsync = ref.watch(adminSecurityIncidentsProvider);
    final actorsAsync = ref.watch(adminThreatActorsProvider(_tab == _SecurityTab.quarantined));

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AdminPageHeader(
            title: 'Security Incident Flow & Threat Intel',
            subtitle: 'Inspect attack vectors, risk-scored threat actors, and isolate malicious source IPs.',
            icon: AdminIconKind.shield,
            actions: [
              AdminSubTabBar<_SecurityTab>(
                value: _tab,
                items: const [
                  AdminSubTabItem(value: _SecurityTab.incidents, label: 'Incidents', icon: AdminIconKind.shield),
                  AdminSubTabItem(value: _SecurityTab.actors, label: 'Threat Intel', icon: AdminIconKind.target),
                  AdminSubTabItem(value: _SecurityTab.quarantined, label: 'Quarantine Jail', icon: AdminIconKind.lock),
                ],
                onChanged: (v) => setState(() => _tab = v),
              ),
              AdminActionButton(
                label: 'Refresh',
                icon: AdminIconKind.refresh,
                onPressed: () {
                  ref.invalidate(adminSecurityIncidentsProvider);
                  ref.invalidate(adminThreatActorsProvider);
                },
              ),
            ],
          ),
          const SizedBox(height: 14),

          if (_tab == _SecurityTab.incidents)
            Expanded(
              child: incidentsAsync.when(
                loading: () => const ShimmerAdminListSkeleton(),
                error: (e, _) => ErrorStateWidget.fromError(
                  error: e,
                  subject: 'security incidents',
                  compact: true,
                  onRetry: () => ref.invalidate(adminSecurityIncidentsProvider),
                ),
                data: (data) => Column(
                  children: [
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final cols = constraints.maxWidth >= 700 ? 4 : 2;
                        const gap = 10.0;
                        final cardW = (constraints.maxWidth - gap * (cols - 1)) / cols;
                        return Wrap(
                          spacing: gap,
                          runSpacing: gap,
                          children: [
                            SizedBox(
                              width: cardW,
                              child: AdminKpiCard(
                                label: 'Total Incidents',
                                value: '${data.total}',
                                subtitle: 'Detected events',
                                icon: AdminIconKind.shield,
                                accentColor: AdminPalette.sky,
                              ),
                            ),
                            SizedBox(
                              width: cardW,
                              child: AdminKpiCard(
                                label: 'Critical',
                                value: '${data.criticalCount}',
                                subtitle: 'Immediate threat',
                                icon: AdminIconKind.xCircle,
                                accentColor: AdminPalette.rose,
                              ),
                            ),
                            SizedBox(
                              width: cardW,
                              child: AdminKpiCard(
                                label: 'High Risk',
                                value: '${data.highCount}',
                                subtitle: 'Elevated severity',
                                icon: AdminIconKind.alertTriangle,
                                accentColor: AdminPalette.amber,
                              ),
                            ),
                            SizedBox(
                              width: cardW,
                              child: AdminKpiCard(
                                label: 'Quarantined IPs',
                                value: '${data.quarantinedIpsCount}',
                                subtitle: 'Actively blocked',
                                icon: AdminIconKind.lock,
                                accentColor: AdminPalette.indigo,
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                    const SizedBox(height: 12),
                    Expanded(
                      child: data.incidents.isEmpty
                          ? const SingleChildScrollView(
                              child: AdminEmptyState(
                                icon: AdminIconKind.shield,
                                title: 'No Active Security Incidents',
                                message: 'Ingress traffic is currently operating within normal baselines.',
                              ),
                            )
                          : ListView.separated(
                              itemCount: data.incidents.length,
                              separatorBuilder: (_, _) => const SizedBox(height: 8),
                              itemBuilder: (_, idx) {
                                final inc = data.incidents[idx];
                                return AdminCard(
                                  padding: const EdgeInsets.all(12),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Wrap(
                                              spacing: 6,
                                              runSpacing: 4,
                                              children: [
                                                AdminStatusPill(
                                                  label: inc.severity,
                                                  color: _sevColor(inc.severity),
                                                ),
                                                AdminStatusPill(
                                                  label: inc.sourceIp,
                                                  color: AdminPalette.sky,
                                                ),
                                                AdminStatusPill(
                                                  label: inc.status,
                                                  color: inc.isQuarantined ? AdminPalette.rose : AdminPalette.amber,
                                                ),
                                              ],
                                            ),
                                            const SizedBox(height: 6),
                                            Text(
                                              inc.title,
                                              style: TextStyle(
                                                fontSize: 13.5,
                                                fontWeight: FontWeight.w600,
                                                color: p.textPrimary,
                                              ),
                                            ),
                                            const SizedBox(height: 3),
                                            Text(
                                              '${inc.targetEndpoint} · ${inc.summary}',
                                              maxLines: 2,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(fontSize: 11.5, color: p.textMuted),
                                            ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      AdminActionButton(
                                        label: inc.isQuarantined ? 'Release' : 'Quarantine',
                                        isDestructive: !inc.isQuarantined,
                                        onPressed: () async {
                                          final ok = inc.isQuarantined
                                              ? await ref.read(adminActionsProvider.notifier).unquarantineIp(inc.sourceIp)
                                              : await ref.read(adminActionsProvider.notifier).quarantineIp(inc.sourceIp, reason: inc.threatType);
                                          if (!context.mounted) return;
                                          if (ok) {
                                            AniToast.success(
                                              context,
                                              inc.isQuarantined
                                                  ? 'Released ${inc.sourceIp}'
                                                  : 'Quarantined ${inc.sourceIp}',
                                            );
                                          } else {
                                            AniToast.error(context, 'Action failed');
                                          }
                                        },
                                      ),
                                    ],
                                  ),
                                );
                              },
                            ),
                    ),
                  ],
                ),
              ),
            )
          else
            Expanded(
              child: actorsAsync.when(
                loading: () => const ShimmerAdminListSkeleton(),
                error: (e, _) => ErrorStateWidget.fromError(
                  error: e,
                  subject: 'threat actors',
                  compact: true,
                  onRetry: () => ref.invalidate(adminThreatActorsProvider),
                ),
                data: (actors) {
                  if (actors.isEmpty) {
                    return SingleChildScrollView(
                      child: AdminEmptyState(
                        icon: AdminIconKind.lock,
                        title: _tab == _SecurityTab.quarantined ? 'Quarantine Jail Empty' : 'No Threat Actors Tracked',
                        message: 'No hosts match the current security posture.',
                      ),
                    );
                  }
                  return ListView.separated(
                    itemCount: actors.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (_, idx) {
                      final a = actors[idx];
                      return AdminCard(
                        padding: const EdgeInsets.all(12),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Wrap(
                                    spacing: 6,
                                    runSpacing: 4,
                                    children: [
                                      Text(
                                        a.ip,
                                        style: TextStyle(
                                          fontSize: 13,
                                          fontFamily: 'monospace',
                                          fontWeight: FontWeight.w700,
                                          color: p.textPrimary,
                                        ),
                                      ),
                                      AdminStatusPill(
                                        label: '${a.riskLevel} (${a.threatScore.round()})',
                                        color: _sevColor(a.riskLevel),
                                      ),
                                      if (a.countryCode.isNotEmpty)
                                        AdminStatusPill(label: a.countryCode, color: AdminPalette.indigo),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    '${a.organization} · ${a.infrastructureType} · ${a.totalIncidents} incidents · ${a.totalQueries} queries',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(fontSize: 11.5, color: p.textMuted),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            AdminActionButton(
                              label: a.isQuarantined ? 'Release' : 'Quarantine',
                              isDestructive: !a.isQuarantined,
                              onPressed: () async {
                                final ok = a.isQuarantined
                                    ? await ref.read(adminActionsProvider.notifier).unquarantineIp(a.ip)
                                    : await ref.read(adminActionsProvider.notifier).quarantineIp(a.ip);
                                if (!context.mounted) return;
                                if (ok) {
                                  AniToast.success(context, a.isQuarantined ? 'Released ${a.ip}' : 'Quarantined ${a.ip}');
                                } else {
                                  AniToast.error(context, 'Action failed');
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
            ),
        ],
      ),
    );
  }
}
