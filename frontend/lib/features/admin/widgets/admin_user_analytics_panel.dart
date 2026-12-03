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

enum _UserAnalyticsTab { behavior, ratings }

class AdminUserAnalyticsPanel extends ConsumerStatefulWidget {
  final UserModel currentUser;

  const AdminUserAnalyticsPanel({super.key, required this.currentUser});

  @override
  ConsumerState<AdminUserAnalyticsPanel> createState() => _AdminUserAnalyticsPanelState();
}

class _AdminUserAnalyticsPanelState extends ConsumerState<AdminUserAnalyticsPanel> {
  _UserAnalyticsTab _tab = _UserAnalyticsTab.behavior;
  final TextEditingController _searchCtrl = TextEditingController();
  String _search = '';
  int? _selectedUserId;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = AdminPalette.of(context);
    final usersAsync = ref.watch(adminUsersProvider(_search));
    final ratingsAsync = _tab == _UserAnalyticsTab.ratings ? ref.watch(adminRatingsProvider(_search)) : null;

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AdminPageHeader(
            title: 'User & Telemetry Analytics',
            subtitle: 'Inspect per-user behavioral affinity profiles, device preferences, and community rating logs.',
            icon: AdminIconKind.target,
            actions: [
              AdminSubTabBar<_UserAnalyticsTab>(
                value: _tab,
                items: const [
                  AdminSubTabItem(value: _UserAnalyticsTab.behavior, label: 'Behavioral Profiles', icon: AdminIconKind.target),
                  AdminSubTabItem(value: _UserAnalyticsTab.ratings, label: 'Ratings Stream', icon: AdminIconKind.activity),
                ],
                onChanged: (v) => setState(() => _tab = v),
              ),
            ],
          ),
          const SizedBox(height: 12),

          AdminCard(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Expanded(
                  child: AdminSearchInput(
                    controller: _searchCtrl,
                    hintText: _tab == _UserAnalyticsTab.behavior
                        ? 'Filter users by username or email...'
                        : 'Filter ratings by user or anime title...',
                    onSubmitted: (v) => setState(() => _search = v.trim()),
                    onClear: () => setState(() => _search = ''),
                  ),
                ),
                const SizedBox(width: 8),
                AdminActionButton(
                  label: 'Filter',
                  icon: AdminIconKind.search,
                  isPrimary: true,
                  onPressed: () => setState(() => _search = _searchCtrl.text.trim()),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          Expanded(
            child: _tab == _UserAnalyticsTab.behavior
                ? usersAsync.when(
                    loading: () => const ShimmerAdminListSkeleton(),
                    error: (e, _) => ErrorStateWidget.fromError(
                      error: e,
                      subject: 'users directory',
                      compact: true,
                      onRetry: () => ref.invalidate(adminUsersProvider),
                    ),
                    data: (users) {
                      if (users.isEmpty) {
                        return const SingleChildScrollView(
                          child: AdminEmptyState(
                            icon: AdminIconKind.users,
                            title: 'No Matching Users',
                            message: 'Try a different username or email filter.',
                          ),
                        );
                      }

                      final activeUserId = _selectedUserId ?? users.first.id;
                      return LayoutBuilder(
                        builder: (context, constraints) {
                          final isWide = constraints.maxWidth >= 880;
                          final userList = ListView.separated(
                            itemCount: users.length,
                            separatorBuilder: (_, _) => const SizedBox(height: 6),
                            itemBuilder: (_, idx) {
                              final u = users[idx];
                              final selected = u.id == activeUserId;
                              return AdminCard(
                                hoverable: true,
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                borderColor: selected ? p.brandBorder : null,
                                backgroundColor: selected ? p.brandSoft : null,
                                onTap: () => setState(() => _selectedUserId = u.id),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            u.username,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 13,
                                              fontWeight: FontWeight.w600,
                                              color: p.textPrimary,
                                            ),
                                          ),
                                          Text(
                                            '${u.watchlistCount} watchlist · ${u.ratingsCount} ratings',
                                            style: TextStyle(fontSize: 11, color: p.textMuted),
                                          ),
                                        ],
                                      ),
                                    ),
                                    AdminStatusPill(
                                      label: u.role.toUpperCase(),
                                      color: selected ? p.brand : AdminPalette.sky,
                                    ),
                                  ],
                                ),
                              );
                            },
                          );

                          final inspector = _UserInsightsInspector(userId: activeUserId);

                          if (!isWide) {
                            return Column(
                              children: [
                                SizedBox(height: 220, child: userList),
                                const SizedBox(height: 12),
                                Expanded(child: inspector),
                              ],
                            );
                          }

                          return Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              SizedBox(width: 310, child: userList),
                              const SizedBox(width: 14),
                              Expanded(child: inspector),
                            ],
                          );
                        },
                      );
                    },
                  )
                : ratingsAsync!.when(
                    loading: () => const ShimmerAdminListSkeleton(),
                    error: (e, _) => ErrorStateWidget.fromError(
                      error: e,
                      subject: 'ratings stream',
                      compact: true,
                      onRetry: () => ref.invalidate(adminRatingsProvider),
                    ),
                    data: (ratings) {
                      if (ratings.isEmpty) {
                        return const SingleChildScrollView(
                          child: AdminEmptyState(
                            icon: AdminIconKind.activity,
                            title: 'No Ratings Found',
                            message: 'No ratings match the current search filter.',
                          ),
                        );
                      }
                      return ListView.separated(
                        itemCount: ratings.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 8),
                        itemBuilder: (_, idx) {
                          final r = ratings[idx];
                          return AdminCard(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                            child: Row(
                              children: [
                                AdminStatusPill(
                                  label: '${r.rating.toStringAsFixed(1)} / 10',
                                  color: AdminPalette.orangeBright,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        r.animeTitle,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: p.textPrimary),
                                      ),
                                      Text(
                                        'By ${r.username} · ${r.createdAt}',
                                        style: TextStyle(fontSize: 11.5, color: p.textMuted),
                                      ),
                                    ],
                                  ),
                                ),
                                if (widget.currentUser.canModerate)
                                  IconButton(
                                    tooltip: 'Delete Rating',
                                    icon: const AdminIcon(AdminIconKind.trash, size: 15, color: AdminPalette.rose),
                                    onPressed: () async {
                                      final confirmed = await AniDialog.confirm(
                                        context: context,
                                        icon: Symbols.delete,
                                        title: 'Delete Rating',
                                        message: 'Remove ${r.username}\'s rating for "${r.animeTitle}"?',
                                        confirmLabel: 'Delete',
                                        isDestructive: true,
                                      );
                                      if (!confirmed || !context.mounted) return;
                                      final ok = await ref.read(adminActionsProvider.notifier).deleteRating(r.id);
                                      if (!context.mounted) return;
                                      if (ok) {
                                        AniToast.success(context, 'Removed rating #${r.id}');
                                      } else {
                                        AniToast.error(context, 'Failed to remove rating');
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

class _UserInsightsInspector extends ConsumerWidget {
  final int userId;

  const _UserInsightsInspector({required this.userId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = AdminPalette.of(context);
    final insightsAsync = ref.watch(adminUserInsightsProvider(userId));

    return insightsAsync.when(
      loading: () => const ShimmerAdminListSkeleton(itemCount: 3, shrinkWrap: true, padding: EdgeInsets.zero),
      error: (e, _) => ErrorStateWidget.fromError(
        error: e,
        subject: 'user behavioral profile',
        compact: true,
        onRetry: () => ref.invalidate(adminUserInsightsProvider(userId)),
      ),
      data: (ins) => SingleChildScrollView(
        child: AdminCard(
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
                          ins.username ?? 'User #$userId',
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: p.textPrimary),
                        ),
                        if (ins.email != null)
                          Text(ins.email!, style: TextStyle(fontSize: 12, color: p.textMuted)),
                      ],
                    ),
                  ),
                  AdminStatusPill(
                    label: ins.lifecycleTier.toUpperCase(),
                    color: AdminPalette.emerald,
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  AdminStatusPill(label: '${ins.totalEvents} Events', color: AdminPalette.sky),
                  AdminStatusPill(label: '${ins.totalDwellMinutes.toStringAsFixed(1)}m Dwell', color: AdminPalette.orangeBright),
                  AdminStatusPill(label: 'Peak: ${ins.peakWindowLabel}', color: AdminPalette.amber),
                  AdminStatusPill(label: 'Device: ${ins.preferredDevice}', color: AdminPalette.indigo),
                ],
              ),
              const SizedBox(height: 16),
              if (ins.topGenres.isNotEmpty) ...[
                Text(
                  'Learned Genre Affinities',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: p.textPrimary),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: ins.topGenres
                      .take(8)
                      .map((g) => AdminStatusPill(label: '${g.name} (${g.count})', color: p.brand))
                      .toList(),
                ),
                const SizedBox(height: 16),
              ],
              if (ins.axisScores.isNotEmpty) ...[
                Text(
                  'Taste Axis Vector',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: p.textPrimary),
                ),
                const SizedBox(height: 8),
                ...ins.axisScores.entries.map((entry) => Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Column(
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(entry.key, style: TextStyle(fontSize: 12, color: p.textSecondary)),
                              Text(
                                '${entry.value.toStringAsFixed(1)}%',
                                style: TextStyle(fontSize: 11.5, fontFamily: 'monospace', color: p.textMuted),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(999),
                            child: LinearProgressIndicator(
                              value: (entry.value / 100).clamp(0.03, 1.0),
                              minHeight: 5,
                              backgroundColor: p.border,
                              valueColor: const AlwaysStoppedAnimation(AdminPalette.orange),
                            ),
                          ),
                        ],
                      ),
                    )),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
