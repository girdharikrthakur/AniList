import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/features/admin/models/admin_models.dart';
import 'package:anitrack/features/admin/providers/admin_provider.dart';

class BehaviorIntelligencePanel extends ConsumerWidget {
  const BehaviorIntelligencePanel({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final behaviorAsync = ref.watch(adminBehaviorAnalyticsProvider);
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return behaviorAsync.when(
      loading: () => const Card(
        child: Padding(
          padding: EdgeInsets.all(20),
          child: Row(
            children: [
              SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
              SizedBox(width: 12),
              Expanded(child: Text('Loading user behavior intelligence...')),
            ],
          ),
        ),
      ),
      error: (_, _) => const SizedBox.shrink(),
      data: (summary) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 16),
            LayoutBuilder(
              builder: (context, constraints) {
                final isMobile = constraints.maxWidth < 640;
                if (isMobile) {
                  return Column(
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: _statBadge(
                              context,
                              label: 'DAU / WAU',
                              value: '${summary.dau} / ${summary.wau}',
                              icon: Symbols.groups,
                              color: cs.primary,
                              isFullWidth: true,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _statBadge(
                              context,
                              label: '30d Events',
                              value: '${summary.totalEvents}',
                              icon: Symbols.analytics,
                              color: Colors.teal,
                              isFullWidth: true,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: _statBadge(
                              context,
                              label: 'Avg Session',
                              value: '${summary.avgSessionMinutes}m',
                              icon: Symbols.timer,
                              color: Colors.amber,
                              isFullWidth: true,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _statBadge(
                              context,
                              label: 'Rec CTR',
                              value: '${summary.recommendationCtrPercent}%',
                              icon: Symbols.ads_click,
                              color: const Color(0xFF10B981),
                              isFullWidth: true,
                            ),
                          ),
                        ],
                      ),
                    ],
                  );
                }

                return Row(
                  children: [
                    Expanded(
                      child: _statBadge(
                        context,
                        label: 'DAU / WAU',
                        value: '${summary.dau} / ${summary.wau}',
                        icon: Symbols.groups,
                        color: cs.primary,
                        isFullWidth: true,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _statBadge(
                        context,
                        label: '30d Events',
                        value: '${summary.totalEvents}',
                        icon: Symbols.analytics,
                        color: Colors.teal,
                        isFullWidth: true,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _statBadge(
                        context,
                        label: 'Avg Session',
                        value: '${summary.avgSessionMinutes}m',
                        icon: Symbols.timer,
                        color: Colors.amber,
                        isFullWidth: true,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _statBadge(
                        context,
                        label: 'Rec CTR',
                        value: '${summary.recommendationCtrPercent}%',
                        icon: Symbols.ads_click,
                        color: const Color(0xFF10B981),
                        isFullWidth: true,
                      ),
                    ),
                  ],
                );
              },
            ),
            if (summary.actionableInsights.isNotEmpty) ...[
              const SizedBox(height: 16),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Automated Product & UX Learning Insights',
                        style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 10),
                      ...summary.actionableInsights.map((ins) {
                        final sevColor = switch (ins.severity) {
                          'high' => cs.error,
                          'medium' => Colors.amber,
                          _ => cs.primary,
                        };
                        return Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: sevColor.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: sevColor.withValues(alpha: 0.25)),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(Symbols.lightbulb, size: 18, color: sevColor),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '${ins.category} · ${ins.title}',
                                      style: theme.textTheme.titleSmall?.copyWith(
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(ins.detail, style: theme.textTheme.bodySmall),
                                  ],
                                ),
                              ),
                              if (ins.metricBadge.isNotEmpty)
                                Chip(
                                  label: Text(
                                    ins.metricBadge,
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                      color: sevColor,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        );
                      }),
                    ],
                  ),
                ),
              ),
            ],
            const SizedBox(height: 16),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'User Conversion Funnels (30d)',
                      style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 12),
                    ...summary.watchlistFunnel.map((step) => _funnelRow(context, step)),
                    if (summary.postEditorFunnel.isNotEmpty) ...[
                      const Divider(height: 20),
                      Text(
                        'Community Post Editor Funnel',
                        style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 8),
                      ...summary.postEditorFunnel.map((step) => _funnelRow(context, step)),
                    ],
                  ],
                ),
              ),
            ),
            if (summary.searchIntelligence.isNotEmpty || summary.deviceBreakdown.isNotEmpty) ...[
              const SizedBox(height: 16),
              LayoutBuilder(
                builder: (context, constraints) {
                  final wide = constraints.maxWidth >= 780;
                  final searchCard = Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Search CTR & Click Rank Intelligence',
                            style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                          ),
                          const SizedBox(height: 8),
                          if (summary.searchIntelligence.isEmpty)
                            const Text('No tracked searches yet.')
                          else
                            ...summary.searchIntelligence.take(6).map(
                              (s) => ListTile(
                                dense: true,
                                contentPadding: EdgeInsets.zero,
                                title: Text('"${s.query}"'),
                                subtitle: Text(
                                  '${s.searches} searches · ${s.clicks} clicks'
                                  '${s.avgClickedRank != null ? ' · avg rank #${s.avgClickedRank}' : ''}',
                                ),
                                trailing: Chip(label: Text('${s.ctrPercent}% CTR')),
                              ),
                            ),
                        ],
                      ),
                    ),
                  );

                  final deviceCard = Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Device & Screen Class UX Matrix',
                            style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                          ),
                          const SizedBox(height: 8),
                          if (summary.deviceBreakdown.isEmpty)
                            const Text('No device class telemetry yet.')
                          else
                            ...summary.deviceBreakdown.map(
                              (d) => ListTile(
                                dense: true,
                                contentPadding: EdgeInsets.zero,
                                leading: const Icon(Symbols.devices, size: 18),
                                title: Text(d.deviceClass),
                                subtitle: Text(
                                  '${d.events} events · ${d.avgDwellSeconds}s avg dwell',
                                ),
                                trailing: d.errors > 0
                                    ? Chip(
                                        label: Text('${d.errors} errors'),
                                        backgroundColor: cs.errorContainer,
                                      )
                                    : const Icon(Symbols.check_circle, size: 18, color: Color(0xFF10B981)),
                              ),
                            ),
                        ],
                      ),
                    ),
                  );

                  if (wide) {
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: searchCard),
                        const SizedBox(width: 12),
                        Expanded(child: deviceCard),
                      ],
                    );
                  }
                  return Column(
                    children: [
                      searchCard,
                      const SizedBox(height: 12),
                      deviceCard,
                    ],
                  );
                },
              ),
            ],
          ],
        );
      },
    );
  }

  Widget _statBadge(
    BuildContext context, {
    required String label,
    required String value,
    required IconData icon,
    required Color color,
    bool isFullWidth = false,
  }) {
    final theme = Theme.of(context);
    return Container(
      width: isFullWidth ? double.infinity : null,
      constraints: isFullWidth ? null : const BoxConstraints(minWidth: 155),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.28)),
      ),
      child: Row(
        mainAxisSize: isFullWidth ? MainAxisSize.max : MainAxisSize.min,
        children: [
          Icon(icon, size: 20, color: color),
          const SizedBox(width: 10),
          Expanded(
            flex: isFullWidth ? 1 : 0,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(value, style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
                Text(label, style: theme.textTheme.labelSmall),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _funnelRow(BuildContext context, BehaviorFunnelStepModel step) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final ratio = (step.conversionPercent / 100.0).clamp(0.0, 1.0);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(step.step, style: theme.textTheme.bodyMedium)),
              Text(
                '${step.count} (${step.conversionPercent}%)',
                style: theme.textTheme.labelMedium?.copyWith(fontWeight: FontWeight.bold),
              ),
            ],
          ),
          const SizedBox(height: 4),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: ratio,
              minHeight: 7,
              backgroundColor: cs.surfaceContainerHighest,
            ),
          ),
        ],
      ),
    );
  }
}
