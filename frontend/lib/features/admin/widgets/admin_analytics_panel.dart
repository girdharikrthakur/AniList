import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:anitrack/features/admin/providers/admin_provider.dart';
import 'package:anitrack/features/admin/widgets/admin_icons.dart';
import 'package:anitrack/features/admin/widgets/admin_ui.dart';
import 'package:anitrack/features/admin/widgets/behavior_intelligence_panel.dart';
import 'package:anitrack/shared/widgets/error_state.dart';
import 'package:anitrack/shared/widgets/loading_shimmer.dart';

enum _AnalyticsTab { overview, insights, funnels, search }

class AdminAnalyticsPanel extends ConsumerStatefulWidget {
  const AdminAnalyticsPanel({super.key});

  @override
  ConsumerState<AdminAnalyticsPanel> createState() => _AdminAnalyticsPanelState();
}

class _AdminAnalyticsPanelState extends ConsumerState<AdminAnalyticsPanel> {
  _AnalyticsTab _tab = _AnalyticsTab.overview;
  int _windowDays = 30;

  @override
  Widget build(BuildContext context) {
    final p = AdminPalette.of(context);
    final userOverviewAsync = ref.watch(adminUserAnalyticsOverviewProvider(_windowDays));
    final behaviorAsync = ref.watch(adminBehaviorAnalyticsProvider);
    final insightsAsync = ref.watch(adminAutomatedInsightsProvider(_windowDays));

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AdminPageHeader(
            title: 'Analytics & BI Telemetry',
            subtitle: 'Product engagement, retention funnels, search intelligence, and automated anomaly signals.',
            icon: AdminIconKind.analytics,
            actions: [
              AdminSubTabBar<int>(
                value: _windowDays,
                items: const [
                  AdminSubTabItem(value: 7, label: '7d'),
                  AdminSubTabItem(value: 30, label: '30d'),
                  AdminSubTabItem(value: 90, label: '90d'),
                ],
                onChanged: (d) => setState(() => _windowDays = d),
              ),
              AdminActionButton(
                label: 'Refresh',
                icon: AdminIconKind.refresh,
                onPressed: () {
                  ref.invalidate(adminUserAnalyticsOverviewProvider(_windowDays));
                  ref.invalidate(adminBehaviorAnalyticsProvider);
                  ref.invalidate(adminAutomatedInsightsProvider(_windowDays));
                },
              ),
            ],
          ),
          const SizedBox(height: 14),
          AdminSubTabBar<_AnalyticsTab>(
            value: _tab,
            items: const [
              AdminSubTabItem(value: _AnalyticsTab.overview, label: 'Overview & Growth', icon: AdminIconKind.analytics),
              AdminSubTabItem(value: _AnalyticsTab.insights, label: 'Automated Insights', icon: AdminIconKind.zap),
              AdminSubTabItem(value: _AnalyticsTab.funnels, label: 'Funnels & Devices', icon: AdminIconKind.sliders),
              AdminSubTabItem(value: _AnalyticsTab.search, label: 'Search CTR', icon: AdminIconKind.search),
            ],
            onChanged: (v) => setState(() => _tab = v),
          ),
          const SizedBox(height: 16),

          if (_tab == _AnalyticsTab.overview) ...[
            userOverviewAsync.when(
              loading: () => const ShimmerAdminListSkeleton(itemCount: 3, shrinkWrap: true, padding: EdgeInsets.zero),
              error: (e, _) => ErrorStateWidget.fromError(
                error: e,
                subject: 'user analytics',
                compact: true,
                onRetry: () => ref.invalidate(adminUserAnalyticsOverviewProvider(_windowDays)),
              ),
              data: (ua) => LayoutBuilder(
                builder: (context, constraints) {
                  final cols = constraints.maxWidth >= 960
                      ? 4
                      : constraints.maxWidth >= 560
                          ? 2
                          : 1;
                  const gap = 12.0;
                  final cardW = (constraints.maxWidth - gap * (cols - 1)) / cols;
                  return Wrap(
                    spacing: gap,
                    runSpacing: gap,
                    children: [
                      SizedBox(
                        width: cardW,
                        child: AdminKpiCard(
                          label: 'DAU / WAU / MAU',
                          value: '${ua.dau} / ${ua.wau} / ${ua.mau}',
                          subtitle: '${ua.dauGrowthPct >= 0 ? '+' : ''}${ua.dauGrowthPct.toStringAsFixed(1)}% DAU delta',
                          icon: AdminIconKind.users,
                          accentColor: AdminPalette.orangeBright,
                        ),
                      ),
                      SizedBox(
                        width: cardW,
                        child: AdminKpiCard(
                          label: 'New Users (${_windowDays}d)',
                          value: '${ua.newUsersPeriod}',
                          subtitle: '${ua.returningUsersPeriod} returning users',
                          icon: AdminIconKind.plus,
                          accentColor: AdminPalette.sky,
                        ),
                      ),
                      SizedBox(
                        width: cardW,
                        child: AdminKpiCard(
                          label: 'Avg Session Dwell',
                          value: '${(ua.avgSessionDurationSec / 60).toStringAsFixed(1)}m',
                          subtitle: '${ua.avgSessionDurationSec.round()}s mean dwell',
                          icon: AdminIconKind.clock,
                          accentColor: AdminPalette.emerald,
                        ),
                      ),
                      SizedBox(
                        width: cardW,
                        child: AdminKpiCard(
                          label: 'Total Accounts',
                          value: '${ua.totalUsers}',
                          subtitle: 'Cumulative registered footprint',
                          icon: AdminIconKind.target,
                          accentColor: AdminPalette.indigo,
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
            const BehaviorIntelligencePanel(),
          ] else if (_tab == _AnalyticsTab.insights) ...[
            insightsAsync.when(
              loading: () => const ShimmerAdminListSkeleton(itemCount: 4, shrinkWrap: true, padding: EdgeInsets.zero),
              error: (e, _) => ErrorStateWidget.fromError(
                error: e,
                subject: 'automated insights',
                compact: true,
                onRetry: () => ref.invalidate(adminAutomatedInsightsProvider(_windowDays)),
              ),
              data: (insights) {
                if (insights.isEmpty) {
                  return const AdminEmptyState(
                    icon: AdminIconKind.zap,
                    title: 'No Anomaly Insights Yet',
                    message: 'Automated signal detection will populate findings as user telemetry accumulates.',
                  );
                }
                return Column(
                  children: insights.map((ins) {
                    final sevColor = switch (ins.severity.toLowerCase()) {
                      'high' => AdminPalette.rose,
                      'medium' => AdminPalette.amber,
                      _ => AdminPalette.sky,
                    };
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: AdminCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                AdminStatusPill(label: ins.severity.toUpperCase(), color: sevColor),
                                const SizedBox(width: 8),
                                AdminStatusPill(label: ins.category, color: p.textMuted),
                                const Spacer(),
                                if (ins.evidenceMetric.isNotEmpty)
                                  Text(
                                    ins.evidenceMetric,
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      fontFamily: 'monospace',
                                      color: sevColor,
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Text(
                              ins.title,
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: p.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              ins.summary,
                              style: TextStyle(fontSize: 12, color: p.textSecondary),
                            ),
                            if (ins.recommendation.isNotEmpty) ...[
                              const SizedBox(height: 8),
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: p.isDark
                                      ? Colors.white.withValues(alpha: 0.03)
                                      : const Color(0xFFF8FAFC),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: p.border),
                                ),
                                child: Text(
                                  'Recommendation: ${ins.recommendation}',
                                  style: TextStyle(fontSize: 11.5, color: p.textMuted),
                                ),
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
          ] else if (_tab == _AnalyticsTab.funnels) ...[
            behaviorAsync.when(
              loading: () => const ShimmerAdminListSkeleton(itemCount: 3, shrinkWrap: true, padding: EdgeInsets.zero),
              error: (e, _) => ErrorStateWidget.fromError(
                error: e,
                subject: 'funnels & devices',
                compact: true,
                onRetry: () => ref.invalidate(adminBehaviorAnalyticsProvider),
              ),
              data: (b) => Column(
                children: [
                  AdminCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Watchlist Conversion Funnel',
                          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: p.textPrimary),
                        ),
                        const SizedBox(height: 12),
                        if (b.watchlistFunnel.isEmpty)
                          Text('No funnel steps recorded yet.', style: TextStyle(fontSize: 12, color: p.textMuted))
                        else
                          ...b.watchlistFunnel.map((s) => Padding(
                                padding: const EdgeInsets.only(bottom: 10),
                                child: Column(
                                  children: [
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                      children: [
                                        Text(s.step, style: TextStyle(fontSize: 12.5, color: p.textPrimary)),
                                        Text(
                                          '${s.count} (${s.conversionPercent.toStringAsFixed(1)}%)',
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontFamily: 'monospace',
                                            color: p.textMuted,
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 5),
                                    ClipRRect(
                                      borderRadius: BorderRadius.circular(999),
                                      child: LinearProgressIndicator(
                                        value: (s.conversionPercent / 100).clamp(0.04, 1.0),
                                        minHeight: 6,
                                        backgroundColor: p.border,
                                        valueColor: const AlwaysStoppedAnimation(AdminPalette.orange),
                                      ),
                                    ),
                                  ],
                                ),
                              )),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  AdminCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Device Class Telemetry',
                          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: p.textPrimary),
                        ),
                        const SizedBox(height: 10),
                        if (b.deviceBreakdown.isEmpty)
                          Text('No device telemetry recorded.', style: TextStyle(fontSize: 12, color: p.textMuted))
                        else
                          ...b.deviceBreakdown.map((d) => Padding(
                                padding: const EdgeInsets.symmetric(vertical: 6),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        d.deviceClass.toUpperCase(),
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w600,
                                          color: p.textPrimary,
                                        ),
                                      ),
                                    ),
                                    AdminStatusPill(label: '${d.events} events', color: AdminPalette.sky),
                                    const SizedBox(width: 8),
                                    AdminStatusPill(
                                      label: '${d.errors} errs',
                                      color: d.errors > 0 ? AdminPalette.rose : AdminPalette.emerald,
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      '${d.avgDwellSeconds.toStringAsFixed(1)}s dwell',
                                      style: TextStyle(fontSize: 11.5, color: p.textMuted),
                                    ),
                                  ],
                                ),
                              )),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ] else ...[
            behaviorAsync.when(
              loading: () => const ShimmerAdminListSkeleton(itemCount: 4, shrinkWrap: true, padding: EdgeInsets.zero),
              error: (e, _) => ErrorStateWidget.fromError(
                error: e,
                subject: 'search CTR',
                compact: true,
                onRetry: () => ref.invalidate(adminBehaviorAnalyticsProvider),
              ),
              data: (b) {
                if (b.searchIntelligence.isEmpty) {
                  return const AdminEmptyState(
                    icon: AdminIconKind.searchOff,
                    title: 'No Search CTR Data Yet',
                    message: 'Search query click-through telemetry will appear once searches occur.',
                  );
                }
                return AdminCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Search Click-Through Intelligence',
                        style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: p.textPrimary),
                      ),
                      const SizedBox(height: 10),
                      ListView.separated(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: b.searchIntelligence.length,
                        separatorBuilder: (_, _) => Divider(height: 1, color: p.border),
                        itemBuilder: (_, idx) {
                          final item = b.searchIntelligence[idx];
                          return Padding(
                            padding: const EdgeInsets.symmetric(vertical: 9),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    '"${item.query}"',
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600,
                                      color: p.textPrimary,
                                    ),
                                  ),
                                ),
                                Text(
                                  '${item.clicks}/${item.searches} clicks',
                                  style: TextStyle(fontSize: 12, color: p.textMuted),
                                ),
                                const SizedBox(width: 10),
                                AdminStatusPill(
                                  label: '${item.ctrPercent.toStringAsFixed(1)}% CTR',
                                  color: item.ctrPercent >= 40 ? AdminPalette.emerald : AdminPalette.amber,
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ],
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
