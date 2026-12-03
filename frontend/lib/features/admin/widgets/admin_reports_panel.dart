import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:anitrack/core/theme/app_transitions.dart';
import 'package:anitrack/features/admin/models/admin_models.dart';
import 'package:anitrack/features/admin/providers/admin_provider.dart';
import 'package:anitrack/features/admin/widgets/admin_icons.dart';
import 'package:anitrack/features/admin/widgets/admin_ui.dart';
import 'package:anitrack/shared/design_system/design_system.dart';
import 'package:anitrack/shared/widgets/error_state.dart';
import 'package:anitrack/shared/widgets/loading_shimmer.dart';

class AdminReportsPanel extends ConsumerStatefulWidget {
  const AdminReportsPanel({super.key});

  @override
  ConsumerState<AdminReportsPanel> createState() => _AdminReportsPanelState();
}

class _AdminReportsPanelState extends ConsumerState<AdminReportsPanel> {
  String _status = '';
  String _severity = '';
  final TextEditingController _searchCtrl = TextEditingController();
  String _search = '';
  int _page = 1;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Color _severityColor(String sev) {
    return switch (sev.toLowerCase()) {
      'critical' => AdminPalette.rose,
      'high' => AdminPalette.orangeBright,
      'medium' => AdminPalette.amber,
      _ => AdminPalette.sky,
    };
  }

  Color _statusColor(String st) {
    return switch (st.toLowerCase()) {
      'resolved' => AdminPalette.emerald,
      'investigating' || 'in_review' => AdminPalette.amber,
      'rejected' || 'duplicate' => const Color(0xFF94A3B8),
      _ => AdminPalette.sky,
    };
  }

  Future<void> _openResolutionDialog(AdminUserReportModel report) async {
    var status = report.status;
    var severity = report.severity;
    final notesCtrl = TextEditingController(text: report.adminNotes ?? '');
    final summaryCtrl = TextEditingController(text: report.resolutionSummary ?? '');
    var saving = false;

    await showAniDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AniDialog(
          title: 'Ticket ${report.ticketId}',
          maxWidth: 540,
          actions: [
            AniButton.ghost(onPressed: saving ? null : () => Navigator.pop(ctx), label: 'Close'),
            AniButton.primary(
              isLoading: saving,
              label: saving ? 'Saving...' : 'Save Resolution',
              onPressed: saving
                  ? null
                  : () async {
                      setModalState(() => saving = true);
                      final ok = await ref.read(adminActionsProvider.notifier).updateReport(report.id, {
                        'status': status,
                        'severity': severity,
                        'admin_notes': notesCtrl.text.trim(),
                        'resolution_summary': summaryCtrl.text.trim(),
                      });
                      if (!ctx.mounted) return;
                      setModalState(() => saving = false);
                      if (ok) {
                        Navigator.pop(ctx);
                        if (mounted) {
                          AniToast.success(context, 'Updated ticket ${report.ticketId}');
                        }
                      } else if (mounted) {
                        AniToast.error(
                          context,
                          ref.read(adminActionsProvider.notifier).lastError ?? 'Failed to update report',
                        );
                      }
                    },
            ),
          ],
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(report.title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                const SizedBox(height: 4),
                Text(
                  '${report.category} · ${report.platform} ${report.appVersion} · ${report.reporterEmail ?? 'anonymous'}',
                  style: const TextStyle(fontSize: 12, color: Color(0xFF94A3B8)),
                ),
                const SizedBox(height: 10),
                Text(report.description, style: const TextStyle(fontSize: 13)),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: AniDropdownFormField<String>(
                        value: status,
                        label: 'Status',
                        items: const [
                          AniDropdownItem(value: 'open', label: 'Open'),
                          AniDropdownItem(value: 'investigating', label: 'Investigating'),
                          AniDropdownItem(value: 'resolved', label: 'Resolved'),
                          AniDropdownItem(value: 'rejected', label: 'Rejected'),
                        ],
                        onChanged: (v) => setModalState(() => status = v),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: AniDropdownFormField<String>(
                        value: severity,
                        label: 'Severity',
                        items: const [
                          AniDropdownItem(value: 'low', label: 'Low'),
                          AniDropdownItem(value: 'medium', label: 'Medium'),
                          AniDropdownItem(value: 'high', label: 'High'),
                          AniDropdownItem(value: 'critical', label: 'Critical'),
                        ],
                        onChanged: (v) => setModalState(() => severity = v),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: notesCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(labelText: 'Internal Admin Notes', isDense: true),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: summaryCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(labelText: 'Resolution Summary', isDense: true),
                ),
              ],
            ),
          ),
        ),
      ),
    ).whenComplete(() {
      notesCtrl.dispose();
      summaryCtrl.dispose();
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = AdminPalette.of(context);
    final reportsAsync = ref.watch(
      adminReportsProvider((
        status: _status,
        severity: _severity,
        category: '',
        search: _search,
        page: _page,
      )),
    );

    const statusFilters = [
      ('', 'All Statuses'),
      ('open', 'Open'),
      ('investigating', 'Investigating'),
      ('resolved', 'Resolved'),
    ];

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AdminPageHeader(
            title: 'Issue & Feedback Reports',
            subtitle: 'Triage user bug reports, data corrections, and content violation tickets.',
            icon: AdminIconKind.flag,
            iconColor: AdminPalette.indigo,
            actions: [
              AdminActionButton(
                label: 'Refresh',
                icon: AdminIconKind.refresh,
                onPressed: () => ref.invalidate(adminReportsProvider),
              ),
            ],
          ),
          const SizedBox(height: 14),

          reportsAsync.when(
            loading: () => const Expanded(child: ShimmerAdminListSkeleton()),
            error: (e, _) => Expanded(
              child: ErrorStateWidget.fromError(
                error: e,
                subject: 'issue reports',
                compact: true,
                onRetry: () => ref.invalidate(adminReportsProvider),
              ),
            ),
            data: (data) => Expanded(
              child: Column(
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
                              label: 'Total Tickets',
                              value: '${data.total}',
                              subtitle: 'All logged reports',
                              icon: AdminIconKind.flag,
                              accentColor: AdminPalette.indigo,
                            ),
                          ),
                          SizedBox(
                            width: cardW,
                            child: AdminKpiCard(
                              label: 'Open Queue',
                              value: '${data.openCount}',
                              subtitle: 'Awaiting triage',
                              icon: AdminIconKind.alertTriangle,
                              accentColor: AdminPalette.sky,
                            ),
                          ),
                          SizedBox(
                            width: cardW,
                            child: AdminKpiCard(
                              label: 'Investigating',
                              value: '${data.investigatingCount}',
                              subtitle: 'In active review',
                              icon: AdminIconKind.clock,
                              accentColor: AdminPalette.amber,
                            ),
                          ),
                          SizedBox(
                            width: cardW,
                            child: AdminKpiCard(
                              label: 'Resolved',
                              value: '${data.resolvedCount}',
                              subtitle: 'Closed tickets',
                              icon: AdminIconKind.checkCircle,
                              accentColor: AdminPalette.emerald,
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 12),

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
                                hintText: 'Search ticket ID, title, or reporter...',
                                onSubmitted: (v) => setState(() {
                                  _search = v.trim();
                                  _page = 1;
                                }),
                                onClear: () => setState(() {
                                  _search = '';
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
                                _search = _searchCtrl.text.trim();
                                _page = 1;
                              }),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              ...statusFilters.map((f) {
                                final active = _status == f.$1;
                                return Padding(
                                  padding: const EdgeInsets.only(right: 8),
                                  child: InkWell(
                                    onTap: () => setState(() {
                                      _status = f.$1;
                                      _page = 1;
                                    }),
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
                              }),
                              const SizedBox(width: 6),
                              for (final sev in const ['critical', 'high'])
                                Padding(
                                  padding: const EdgeInsets.only(right: 8),
                                  child: InkWell(
                                    onTap: () => setState(() {
                                      _severity = _severity == sev ? '' : sev;
                                      _page = 1;
                                    }),
                                    borderRadius: BorderRadius.circular(8),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                      decoration: BoxDecoration(
                                        color: _severity == sev
                                            ? _severityColor(sev).withValues(alpha: 0.14)
                                            : Colors.transparent,
                                        borderRadius: BorderRadius.circular(8),
                                        border: Border.all(
                                          color: _severity == sev ? _severityColor(sev) : p.border,
                                        ),
                                      ),
                                      child: Text(
                                        sev.toUpperCase(),
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w600,
                                          color: _severity == sev ? _severityColor(sev) : p.textMuted,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),

                  Expanded(
                    child: data.items.isEmpty
                        ? const SingleChildScrollView(
                            child: AdminEmptyState(
                              icon: AdminIconKind.flag,
                              title: 'No Tickets Match Filter',
                              message: 'All clear for the selected report queue.',
                            ),
                          )
                        : ListView.separated(
                            itemCount: data.items.length,
                            separatorBuilder: (_, _) => const SizedBox(height: 8),
                            itemBuilder: (_, idx) {
                              final r = data.items[idx];
                              return AdminCard(
                                hoverable: true,
                                onTap: () => _openResolutionDialog(r),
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
                                            crossAxisAlignment: WrapCrossAlignment.center,
                                            children: [
                                              Text(
                                                r.ticketId,
                                                style: TextStyle(
                                                  fontSize: 11.5,
                                                  fontFamily: 'monospace',
                                                  fontWeight: FontWeight.w700,
                                                  color: p.brand,
                                                ),
                                              ),
                                              AdminStatusPill(
                                                label: r.status.toUpperCase(),
                                                color: _statusColor(r.status),
                                              ),
                                              AdminStatusPill(
                                                label: r.severity.toUpperCase(),
                                                color: _severityColor(r.severity),
                                              ),
                                              AdminStatusPill(label: r.category, color: p.textMuted),
                                            ],
                                          ),
                                          const SizedBox(height: 6),
                                          Text(
                                            r.title,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 13.5,
                                              fontWeight: FontWeight.w600,
                                              color: p.textPrimary,
                                            ),
                                          ),
                                          const SizedBox(height: 3),
                                          Text(
                                            '${r.platform} · ${r.reporterEmail ?? 'anonymous'} · ${r.createdAt}',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(fontSize: 11, color: p.textMuted),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    AdminActionButton(
                                      label: 'Inspect',
                                      onPressed: () => _openResolutionDialog(r),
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
          ),
        ],
      ),
    );
  }
}
