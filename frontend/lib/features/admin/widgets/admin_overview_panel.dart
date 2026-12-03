import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:anitrack/features/admin/providers/admin_provider.dart';
import 'package:anitrack/features/admin/widgets/admin_charts.dart';
import 'package:anitrack/features/admin/widgets/admin_icons.dart';
import 'package:anitrack/features/admin/widgets/admin_ui.dart';
import 'package:anitrack/features/admin/widgets/behavior_intelligence_panel.dart';
import 'package:anitrack/features/auth/models/user_model.dart';
import 'package:anitrack/shared/widgets/error_state.dart';
import 'package:anitrack/shared/widgets/loading_shimmer.dart';

class AdminOverviewPanel extends ConsumerWidget {
  final UserModel currentUser;
  final VoidCallback onCreateAnime;
  final VoidCallback onBulkImport;
  final Future<void> Function() onRepairAssets;
  final VoidCallback onOpenCatalog;

  const AdminOverviewPanel({
    super.key,
    required this.currentUser,
    required this.onCreateAnime,
    required this.onBulkImport,
    required this.onRepairAssets,
    required this.onOpenCatalog,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final analyticsAsync = ref.watch(adminAnalyticsProvider);
    final p = AdminPalette.of(context);

    return analyticsAsync.when(
      loading: () => const ShimmerAdminOverviewSkeleton(),
      error: (err, _) => ErrorStateWidget.fromError(
        error: err,
        subject: 'overview analytics',
        onRetry: () => ref.invalidate(adminAnalyticsProvider),
      ),
      data: (overview) {
        final stats = overview.stats;
        final missingArtwork = stats.missingCoverCount + stats.missingBannerCount;
        final enrichedCount = math.max(
          0,
          stats.totalAnime - math.max(stats.missingCoverCount, stats.missingBannerCount),
        );
        final lastSyncText = stats.lastSyncAt ?? 'Never';

        final kpis = [
          (
            label: 'Total Anime',
            value: _formatInt(stats.totalAnime),
            sub: '${stats.customAnime} custom · ${_formatInt(stats.totalEpisodesCount)} episodes',
            icon: AdminIconKind.film,
            color: AdminPalette.orangeBright,
          ),
          (
            label: 'Registered Users',
            value: _formatInt(stats.totalUsers),
            sub: '${_formatInt(stats.activeUsers)} active accounts',
            icon: AdminIconKind.users,
            color: AdminPalette.sky,
          ),
          (
            label: 'Community Engagement',
            value: _formatInt(stats.totalRatings),
            sub: '${_formatInt(stats.totalWatchlistItems)} watchlist entries',
            icon: AdminIconKind.target,
            color: AdminPalette.amber,
          ),
          (
            label: 'Artwork Health',
            value: '$missingArtwork',
            sub: '${stats.missingCoverCount} missing covers · ${stats.missingBannerCount} missing banners',
            icon: AdminIconKind.imageOff,
            color: missingArtwork > 0 ? AdminPalette.rose : AdminPalette.emerald,
          ),
          (
            label: 'Catalog Completeness',
            value: '${stats.catalogCompletenessPct.toStringAsFixed(stats.catalogCompletenessPct % 1 == 0 ? 0 : 1)}%',
            sub: '$enrichedCount of ${stats.totalAnime} fully enriched',
            icon: AdminIconKind.checkCircle,
            color: AdminPalette.emerald,
          ),
          (
            label: 'Cache Efficiency',
            value: '${stats.cacheHitRatioPct.toStringAsFixed(stats.cacheHitRatioPct % 1 == 0 ? 0 : 1)}%',
            sub: '${stats.inFlightRequests} in-flight · zero-disk latency',
            icon: AdminIconKind.zap,
            color: AdminPalette.indigo,
          ),
        ];

        final mergedSeries = List.generate(overview.dailySignups.length, (i) {
          final s = overview.dailySignups[i];
          final r = i < overview.dailyRatings.length ? overview.dailyRatings[i].value : 0;
          final shortLabel = s.label.length > 5 ? s.label.substring(5) : s.label;
          return ActivityChartPoint(label: shortLabel, ratings: r, signups: s.value);
        });

        final formatBars = overview.formatBreakdown
            .map((e) => FormatBarItem(name: e.name, count: e.count))
            .toList();

        return RefreshIndicator(
          onRefresh: () async => ref.invalidate(adminAnalyticsProvider),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AdminPageHeader(
                  title: 'Executive Overview & BI Telemetry',
                  subtitle:
                      'Last catalog sync: $lastSyncText (${stats.lastSyncStatus}) · ${stats.curationsCount} active spotlight pins',
                  actions: [
                    AdminActionButton(
                      label: 'Refresh',
                      icon: AdminIconKind.refresh,
                      onPressed: () => ref.invalidate(adminAnalyticsProvider),
                    ),
                    if (currentUser.canManageCatalog) ...[
                      AdminActionButton(
                        label: 'Repair Assets',
                        icon: AdminIconKind.wrench,
                        iconColor: AdminPalette.orangeBright,
                        onPressed: onRepairAssets,
                      ),
                      AdminActionButton(
                        label: 'Bulk Import',
                        icon: AdminIconKind.download,
                        iconColor: AdminPalette.sky,
                        onPressed: onBulkImport,
                      ),
                      AdminActionButton(
                        label: 'New Anime',
                        icon: AdminIconKind.plus,
                        isPrimary: true,
                        onPressed: onCreateAnime,
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 16),

                // 6-Card KPI Bento Grid
                LayoutBuilder(
                  builder: (context, constraints) {
                    final w = constraints.maxWidth;
                    final cols = w >= 1280
                        ? 6
                        : w >= 900
                            ? 3
                            : w >= 540
                                ? 2
                                : 1;
                    final gap = 12.0;
                    final cardW = (w - gap * (cols - 1)) / cols;
                    return Wrap(
                      spacing: gap,
                      runSpacing: gap,
                      children: kpis.map((k) {
                        return SizedBox(
                          width: cardW,
                          child: AdminKpiCard(
                            label: k.label,
                            value: k.value,
                            subtitle: k.sub,
                            icon: k.icon,
                            accentColor: k.color,
                          ),
                        );
                      }).toList(),
                    );
                  },
                ),
                const SizedBox(height: 16),

                // Upstream Provider & DB Health Strip
                AdminCard(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final narrow = constraints.maxWidth < 680;
                      final title = Text(
                        'UPSTREAM PROVIDER & DB HEALTH',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.7,
                          color: p.textMuted,
                        ),
                      );
                      final pills = Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: stats.apiHealth.entries.map((entry) {
                          final lower = entry.value.toLowerCase();
                          final ok = lower.contains('ok') || lower.contains('online') || lower.contains('healthy');
                          return AdminStatusPill(
                            label: '${_capitalize(entry.key)}: ${entry.value}',
                            color: ok ? AdminPalette.emerald : AdminPalette.amber,
                            icon: ok ? AdminIconKind.checkCircle : AdminIconKind.alertTriangle,
                          );
                        }).toList(),
                      );
                      if (narrow) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [title, const SizedBox(height: 10), pills],
                        );
                      }
                      return Row(
                        children: [
                          title,
                          const SizedBox(width: 16),
                          Expanded(child: Align(alignment: Alignment.centerRight, child: pills)),
                        ],
                      );
                    },
                  ),
                ),
                const SizedBox(height: 16),

                // Charts Row (2:1 split on desktop)
                LayoutBuilder(
                  builder: (context, constraints) {
                    final isDesktop = constraints.maxWidth >= 960;
                    final activityCard = AdminCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '14-Day Community Activity',
                                      style: TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w600,
                                        color: p.textPrimary,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      'Daily user signups vs. AniTrack community ratings submitted',
                                      style: TextStyle(fontSize: 11.5, color: p.textMuted),
                                    ),
                                  ],
                                ),
                              ),
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  _legendDot('Ratings', AdminPalette.orange),
                                  const SizedBox(width: 12),
                                  _legendDot('Signups', AdminPalette.sky),
                                ],
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          AdminActivityAreaChart(points: mergedSeries, height: 225),
                        ],
                      ),
                    );

                    final formatCard = AdminCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Catalog Format Mix',
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                              color: p.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Distribution by media format',
                            style: TextStyle(fontSize: 11.5, color: p.textMuted),
                          ),
                          const SizedBox(height: 14),
                          AdminFormatBarChart(items: formatBars, height: 225),
                        ],
                      ),
                    );

                    if (!isDesktop) {
                      return Column(
                        children: [
                          activityCard,
                          const SizedBox(height: 14),
                          formatCard,
                        ],
                      );
                    }
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(flex: 2, child: activityCard),
                        const SizedBox(width: 14),
                        Expanded(flex: 1, child: formatCard),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 16),

                // Bottom Split: Zero-Result Search Insights & Top Catalog Genres
                LayoutBuilder(
                  builder: (context, constraints) {
                    final isWide = constraints.maxWidth >= 860;
                    final maxGenreCount = overview.topGenres.isNotEmpty
                        ? math.max(1, overview.topGenres.first.count)
                        : 1;

                    final searchGapsCard = AdminCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const AdminIcon(AdminIconKind.search, size: 15, color: AdminPalette.rose),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'Zero-Result Search Insights',
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w600,
                                    color: p.textPrimary,
                                  ),
                                ),
                              ),
                              if (currentUser.canManageCatalog)
                                InkWell(
                                  onTap: onBulkImport,
                                  borderRadius: BorderRadius.circular(6),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          'Import Missing',
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w600,
                                            color: p.brand,
                                          ),
                                        ),
                                        const SizedBox(width: 4),
                                        AdminIcon(AdminIconKind.arrowRight, size: 12, color: p.brand),
                                      ],
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          if (overview.zeroResultSearches.isEmpty)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 20),
                              child: Center(
                                child: Text(
                                  'No failed searches recorded yet. Missing title queries appear here.',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(fontSize: 12, color: p.textMuted),
                                ),
                              ),
                            )
                          else
                            ListView.separated(
                              shrinkWrap: true,
                              physics: const NeverScrollableScrollPhysics(),
                              itemCount: math.min(8, overview.zeroResultSearches.length),
                              separatorBuilder: (_, _) => Divider(height: 1, color: p.border),
                              itemBuilder: (_, idx) {
                                final q = overview.zeroResultSearches[idx];
                                return Padding(
                                  padding: const EdgeInsets.symmetric(vertical: 9),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          '"${q.query}"',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w500,
                                            color: p.textPrimary,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                        decoration: BoxDecoration(
                                          color: AdminPalette.rose.withValues(alpha: 0.12),
                                          borderRadius: BorderRadius.circular(6),
                                        ),
                                        child: Text(
                                          '${q.hits} misses',
                                          style: const TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w600,
                                            color: AdminPalette.rose,
                                            fontFeatures: [FontFeature.tabularFigures()],
                                          ),
                                        ),
                                      ),
                                      if (currentUser.canManageCatalog) ...[
                                        const SizedBox(width: 8),
                                        InkWell(
                                          onTap: onBulkImport,
                                          borderRadius: BorderRadius.circular(6),
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                            decoration: BoxDecoration(
                                              color: AdminPalette.orange,
                                              borderRadius: BorderRadius.circular(6),
                                            ),
                                            child: const Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                AdminIcon(AdminIconKind.plus, size: 11, color: Colors.white),
                                                SizedBox(width: 3),
                                                Text(
                                                  'Import',
                                                  style: TextStyle(
                                                    fontSize: 11,
                                                    fontWeight: FontWeight.w600,
                                                    color: Colors.white,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                );
                              },
                            ),
                        ],
                      ),
                    );

                    final topGenresCard = AdminCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  'Top Catalog Genres',
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w600,
                                    color: p.textPrimary,
                                  ),
                                ),
                              ),
                              InkWell(
                                onTap: onOpenCatalog,
                                borderRadius: BorderRadius.circular(6),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        'Open Catalog',
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                          color: p.brand,
                                        ),
                                      ),
                                      const SizedBox(width: 4),
                                      AdminIcon(AdminIconKind.arrowRight, size: 12, color: p.brand),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          if (overview.topGenres.isEmpty)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 20),
                              child: Center(
                                child: Text('No genre data yet', style: TextStyle(fontSize: 12, color: p.textMuted)),
                              ),
                            )
                          else
                            Column(
                              children: overview.topGenres.take(8).map((g) {
                                final ratio = (g.count / maxGenreCount).clamp(0.08, 1.0);
                                return Padding(
                                  padding: const EdgeInsets.only(bottom: 10),
                                  child: Column(
                                    children: [
                                      Row(
                                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                        children: [
                                          Text(
                                            g.name,
                                            style: TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w500,
                                              color: p.textPrimary,
                                            ),
                                          ),
                                          Text(
                                            '${g.count}',
                                            style: TextStyle(
                                              fontSize: 12,
                                              fontFamily: 'monospace',
                                              color: p.textMuted,
                                              fontFeatures: const [FontFeature.tabularFigures()],
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 5),
                                      ClipRRect(
                                        borderRadius: BorderRadius.circular(999),
                                        child: Container(
                                          height: 6,
                                          width: double.infinity,
                                          color: p.isDark
                                              ? Colors.white.withValues(alpha: 0.06)
                                              : const Color(0xFFF1F5F9),
                                          alignment: Alignment.centerLeft,
                                          child: FractionallySizedBox(
                                            widthFactor: ratio,
                                            child: Container(
                                              decoration: const BoxDecoration(
                                                gradient: LinearGradient(
                                                  colors: [AdminPalette.orangeBright, AdminPalette.amber],
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              }).toList(),
                            ),
                        ],
                      ),
                    );

                    if (!isWide) {
                      return Column(
                        children: [
                          searchGapsCard,
                          const SizedBox(height: 14),
                          topGenresCard,
                        ],
                      );
                    }
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: searchGapsCard),
                        const SizedBox(width: 14),
                        Expanded(child: topGenresCard),
                      ],
                    );
                  },
                ),

                const SizedBox(height: 8),
                const BehaviorIntelligencePanel(),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _legendDot(String label, Color color) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w500, color: color),
        ),
      ],
    );
  }

  String _formatInt(int value) {
    final s = value.toString();
    final buf = StringBuffer();
    for (int i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) buf.write(',');
      buf.write(s[i]);
    }
    return buf.toString();
  }

  String _capitalize(String s) {
    if (s.isEmpty) return s;
    return s[0].toUpperCase() + s.substring(1);
  }
}
