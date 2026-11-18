import 'dart:math';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/constants/app_breakpoints.dart';
import 'package:anitrack/core/theme/app_transitions.dart';
import 'package:anitrack/features/admin/models/admin_models.dart';
import 'package:anitrack/features/admin/providers/admin_provider.dart';
import 'package:anitrack/features/admin/screens/add_custom_anime_screen.dart';
import 'package:anitrack/features/admin/screens/import_anime_screen.dart';
import 'package:anitrack/features/admin/widgets/behavior_intelligence_panel.dart';
import 'package:anitrack/features/admin/widgets/creator_studio_panel.dart';
import 'package:anitrack/features/admin/widgets/edit_anime_sheet.dart';
import 'package:anitrack/features/admin/widgets/hall_of_fame_panel.dart';
import 'package:anitrack/features/admin/widgets/social_webhook_broadcaster_dialog.dart';
import 'package:anitrack/features/auth/models/user_model.dart';
import 'package:anitrack/features/auth/providers/auth_state_provider.dart';
import 'package:anitrack/shared/design_system/design_system.dart';
import 'package:anitrack/shared/widgets/error_state.dart';
import 'package:anitrack/shared/widgets/loading_shimmer.dart';

enum _AdminSection {
  overview('Overview', Symbols.dashboard),
  creator('Creator Studio', Symbols.campaign),
  catalog('Catalog', Symbols.movie),
  hallOfFame('Hall of Fame', Symbols.emoji_events),
  curations('Spotlights', Symbols.view_carousel),
  users('Users', Symbols.group),
  flags('Feature Flags', Symbols.toggle_on),
  governance('Governance', Symbols.admin_panel_settings);

  final String label;
  final IconData icon;
  const _AdminSection(this.label, this.icon);
}

class AdminDashboardScreen extends ConsumerStatefulWidget {
  const AdminDashboardScreen({super.key});

  @override
  ConsumerState<AdminDashboardScreen> createState() => _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends ConsumerState<AdminDashboardScreen> {
  _AdminSection _activeSection = _AdminSection.overview;

  // Catalog state
  final TextEditingController _catalogSearchCtrl = TextEditingController();
  String _catalogQuery = '';
  String _catalogFilter = 'all';
  int _catalogPage = 1;

  // Curation form state
  String _curationSurface = 'hero';
  final TextEditingController _curationSlotCtrl = TextEditingController(text: 'hero_1');
  final TextEditingController _curationAnimeIdCtrl = TextEditingController();
  final TextEditingController _curationTitleCtrl = TextEditingController();

  // Users / Ratings state
  bool _showRatingsTab = false;
  final TextEditingController _userSearchCtrl = TextEditingController();
  String _userSearch = '';

  // Feature Flags state
  String _flagsCategory = 'all';
  final TextEditingController _flagsSearchCtrl = TextEditingController();
  String _flagsSearch = '';

  // Bulk selection sets
  final Set<int> _selectedCatalogIds = <int>{};
  final Set<int> _selectedCurationIds = <int>{};
  final Set<int> _selectedUserIds = <int>{};
  final Set<int> _selectedRatingIds = <int>{};

  @override
  void dispose() {
    _catalogSearchCtrl.dispose();
    _curationSlotCtrl.dispose();
    _curationAnimeIdCtrl.dispose();
    _curationTitleCtrl.dispose();
    _userSearchCtrl.dispose();
    _flagsSearchCtrl.dispose();
    super.dispose();
  }

  void _showSnack(String message, {bool error = false}) {
    if (!mounted) return;
    if (error) {
      AniToast.error(context, message);
    } else {
      AniToast.success(context, message);
    }
  }

  void _reportActionResult(bool ok, String successMsg, String fallbackError) {
    if (!mounted) return;
    if (ok) {
      AniToast.success(context, successMsg);
    } else {
      AniToast.error(
        context,
        ref.read(adminActionsProvider.notifier).lastError ?? fallbackError,
      );
    }
  }

  void _refreshAll(UserModel? user) {
    if (user == null || !user.isAdmin) return;
    if (user.canViewAnalytics) {
      ref.invalidate(adminAnalyticsProvider);
      ref.invalidate(adminBehaviorAnalyticsProvider);
      ref.invalidate(creatorOpportunitiesProvider);
      ref.invalidate(adminAuditLogsProvider);
    }
    ref.invalidate(adminDashboardProvider);
    ref.invalidate(adminCatalogProvider);
    ref.invalidate(adminCurationsProvider);
    ref.invalidate(adminHallOfFameProvider);
    if (user.canModerate) {
      ref.invalidate(adminUsersProvider);
      ref.invalidate(adminRatingsProvider);
    }
    ref.invalidate(adminSettingsProvider);
    ref.invalidate(syncLogsProvider);
  }

  List<_AdminSection> _visibleSectionsFor(UserModel user) {
    return [
      if (user.canViewAnalytics) _AdminSection.overview,
      if (user.canViewAnalytics) _AdminSection.creator,
      _AdminSection.catalog,
      _AdminSection.hallOfFame,
      _AdminSection.curations,
      if (user.canModerate) _AdminSection.users,
      _AdminSection.flags,
      _AdminSection.governance,
    ];
  }

  @override
  Widget build(BuildContext context) {
    final currentUser = ref.watch(currentUserProvider);
    if (currentUser == null || !currentUser.isAdmin) {
      return Scaffold(
        appBar: AppBar(title: const Text('AniTrack Enterprise Control Plane')),
        body: const ErrorStateWidget(
          title: 'Admin Access Required',
          message: 'Your account does not have administrative permissions for this workspace.',
          icon: Symbols.lock,
        ),
      );
    }

    final width = MediaQuery.sizeOf(context).width;
    final isWide = width >= AppBreakpoints.tablet;
    final sections = _visibleSectionsFor(currentUser);
    final activeSection = sections.contains(_activeSection) ? _activeSection : sections.first;
    final selectedIndex = sections.indexOf(activeSection);

    final sectionView = KeyedSubtree(
      key: ValueKey(activeSection),
      child: switch (activeSection) {
        _AdminSection.overview => _buildOverviewTab(currentUser),
        _AdminSection.creator => const CreatorStudioPanel(),
        _AdminSection.catalog => _buildCatalogTab(currentUser),
        _AdminSection.hallOfFame => HallOfFamePanel(currentUser: currentUser),
        _AdminSection.curations => _buildCurationsTab(currentUser),
        _AdminSection.users => _buildUsersRatingsTab(currentUser),
        _AdminSection.flags => _buildFeatureFlagsTab(currentUser),
        _AdminSection.governance => _buildGovernanceTab(currentUser),
      },
    );
    final body = AniContentSwitcher(
      duration: AppMotion.tabDuration,
      animateSize: false,
      child: sectionView,
    );

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'AniTrack Enterprise Control Plane',
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          if (currentUser.canManageCatalog) ...[
            IconButton(
              tooltip: 'Add Custom Anime',
              icon: const Icon(Symbols.add_circle),
              onPressed: () => Navigator.of(context).push(
                PageRouteBuilder(
                  pageBuilder: (_, a, sa) => const AddCustomAnimeScreen(),
                  transitionsBuilder: (ctx, a, sa, child) =>
                      buildAniPageTransition(
                    context: ctx,
                    animation: a,
                    secondaryAnimation: sa,
                    child: child,
                    style: AniRouteStyle.slideRightFade,
                  ),
                ),
              ),
            ),
            IconButton(
              tooltip: 'Import by ID',
              icon: const Icon(Symbols.download),
              onPressed: () => Navigator.of(context).push(
                PageRouteBuilder(
                  pageBuilder: (_, a, sa) => const ImportAnimeScreen(),
                  transitionsBuilder: (ctx, a, sa, child) =>
                      buildAniPageTransition(
                    context: ctx,
                    animation: a,
                    secondaryAnimation: sa,
                    child: child,
                    style: AniRouteStyle.slideRightFade,
                  ),
                ),
              ),
            ),
          ],
          IconButton(
            tooltip: 'Social Broadcaster',
            icon: const Icon(Symbols.campaign),
            onPressed: () => SocialWebhookBroadcasterDialog.show(context),
          ),
          IconButton(
            tooltip: 'Refresh Control Plane',
            icon: const Icon(Symbols.refresh),
            onPressed: () => _refreshAll(currentUser),
          ),
        ],
        bottom: isWide
            ? null
            : PreferredSize(
                preferredSize: const Size.fromHeight(48),
                child: Container(
                  height: 48,
                  decoration: BoxDecoration(
                    border: Border(
                      bottom: BorderSide(
                        color: Theme.of(context).colorScheme.outlineVariant.withValues(alpha: 0.3),
                        width: 1,
                      ),
                    ),
                  ),
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    itemCount: sections.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 8),
                    itemBuilder: (context, i) {
                      final s = sections[i];
                      final isSelected = s == activeSection;
                      return AniFilterChip(
                        icon: s.icon,
                        label: s.label,
                        isSelected: isSelected,
                        onSelected: (_) => setState(() => _activeSection = s),
                      );
                    },
                  ),
                ),
              ),
      ),
      body: isWide
          ? Row(
              children: [
                NavigationRail(
                  selectedIndex: selectedIndex,
                  onDestinationSelected: (i) => setState(() => _activeSection = sections[i]),
                  labelType: NavigationRailLabelType.all,
                  destinations: sections
                      .map((d) => NavigationRailDestination(
                            icon: Icon(d.icon),
                            label: Text(d.label),
                          ))
                      .toList(),
                ),
                const VerticalDivider(width: 1),
                Expanded(child: body),
              ],
            )
          : body,
      bottomNavigationBar: null,
    );
  }

  Widget _buildOverviewTab(UserModel currentUser) {
    final analyticsAsync = ref.watch(adminAnalyticsProvider);
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return analyticsAsync.when(
      loading: () => const ShimmerAdminOverviewSkeleton(),
      error: (err, _) => ErrorStateWidget.fromError(
        error: err,
        subject: 'admin analytics',
        onRetry: () => ref.invalidate(adminAnalyticsProvider),
      ),
      data: (overview) {
        final stats = overview.stats;
        return RefreshIndicator(
          onRefresh: () async => _refreshAll(currentUser),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                LayoutBuilder(
                  builder: (context, constraints) {
                    final card1 = _metricCard(
                      title: 'Catalog Titles',
                      value: '${stats.totalAnime}',
                      sub: '${stats.customAnime} custom · ${stats.totalEpisodesCount} eps',
                      icon: Symbols.movie,
                      color: cs.primary,
                      width: double.infinity,
                    );
                    final card2 = _metricCard(
                      title: 'Users',
                      value: '${stats.totalUsers}',
                      sub: '${stats.activeUsers} active accounts',
                      icon: Symbols.group,
                      color: Colors.cyan,
                      width: double.infinity,
                    );
                    final card3 = _metricCard(
                      title: 'Engagement',
                      value: '${stats.totalRatings}',
                      sub: '${stats.totalWatchlistItems} watchlist items',
                      icon: Symbols.rate_review,
                      color: Colors.amber,
                      width: double.infinity,
                    );
                    final card4 = _metricCard(
                      title: 'Missing Artwork',
                      value: '${stats.missingCoverCount + stats.missingBannerCount}',
                      sub: '${stats.missingCoverCount} covers · ${stats.missingBannerCount} banners',
                      icon: Symbols.broken_image,
                      color: cs.error,
                      width: double.infinity,
                    );

                    if (constraints.maxWidth >= 960) {
                      return IntrinsicHeight(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(child: card1),
                            const SizedBox(width: 12),
                            Expanded(child: card2),
                            const SizedBox(width: 12),
                            Expanded(child: card3),
                            const SizedBox(width: 12),
                            Expanded(child: card4),
                          ],
                        ),
                      );
                    } else if (constraints.maxWidth >= 600) {
                      return Column(
                        children: [
                          IntrinsicHeight(
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Expanded(child: card1),
                                const SizedBox(width: 12),
                                Expanded(child: card2),
                              ],
                            ),
                          ),
                          const SizedBox(height: 12),
                          IntrinsicHeight(
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Expanded(child: card3),
                                const SizedBox(width: 12),
                                Expanded(child: card4),
                              ],
                            ),
                          ),
                        ],
                      );
                    } else {
                      return Column(
                        children: [
                          card1,
                          const SizedBox(height: 10),
                          card2,
                          const SizedBox(height: 10),
                          card3,
                          const SizedBox(height: 10),
                          card4,
                        ],
                      );
                    }
                  },
                ),
                const SizedBox(height: 20),
                if (currentUser.canManageCatalog) ...[
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  'Quick Enterprise Operations',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                'Sync: ${stats.lastSyncStatus}',
                                style: theme.textTheme.bodySmall,
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          LayoutBuilder(
                            builder: (context, opConstraints) {
                              final createBtn = AniButton.primary(
                                onPressed: () => Navigator.of(context).push(
                                  MaterialPageRoute(builder: (_) => const AddCustomAnimeScreen()),
                                ),
                                icon: Symbols.add,
                                label: 'Create Anime',
                                isFullWidth: true,
                              );

                              final importBtn = AniButton.outline(
                                onPressed: () => Navigator.of(context).push(
                                  MaterialPageRoute(builder: (_) => const ImportAnimeScreen()),
                                ),
                                icon: Symbols.download,
                                label: 'Import by ID',
                                isFullWidth: true,
                              );

                              final repairBtn = AniButton.outline(
                                onPressed: () async {
                                  final confirmed = await AniDialog.confirm(
                                    context: context,
                                    icon: Symbols.auto_fix_high,
                                    title: 'Repair Missing Artwork',
                                    message: 'Scan up to 15 incomplete catalog titles and backfill artwork from external sources?',
                                    confirmLabel: 'Run Repair',
                                  );
                                  if (!confirmed || !mounted) return;
                                  final res = await ref
                                      .read(adminActionsProvider.notifier)
                                      .repairMissingAssets(limit: 15);
                                  if (!mounted) return;
                                  if (res != null) {
                                    _showSnack('Repaired ${res['repaired']} / ${res['scanned']} incomplete items');
                                  } else {
                                    _showSnack(
                                      ref.read(adminActionsProvider.notifier).lastError ?? 'Artwork repair failed',
                                      error: true,
                                    );
                                  }
                                },
                                icon: Symbols.auto_fix_high,
                                label: 'Repair Artwork',
                                isFullWidth: true,
                              );

                              final syncBtn = AniButton.outline(
                                onPressed: () async {
                                  final confirmed = await AniDialog.confirm(
                                    context: context,
                                    icon: Symbols.sync,
                                    title: 'Run Full Sync',
                                    message: 'Trigger a full catalog sync job in the background?',
                                    confirmLabel: 'Trigger Sync',
                                  );
                                  if (!confirmed || !mounted) return;
                                  final ok = await ref
                                      .read(adminActionsProvider.notifier)
                                      .triggerSync(job: 'all');
                                  _reportActionResult(ok, 'Full sync dispatched', 'Sync failed');
                                },
                                icon: Symbols.sync,
                                label: 'Run Full Sync',
                                isFullWidth: true,
                              );

                              if (opConstraints.maxWidth >= 840) {
                                return Row(
                                  children: [
                                    Expanded(child: createBtn),
                                    const SizedBox(width: 8),
                                    Expanded(child: importBtn),
                                    const SizedBox(width: 8),
                                    Expanded(child: repairBtn),
                                    const SizedBox(width: 8),
                                    Expanded(child: syncBtn),
                                  ],
                                );
                              } else {
                                return Column(
                                  crossAxisAlignment: CrossAxisAlignment.stretch,
                                  children: [
                                    Row(
                                      children: [
                                        Expanded(child: createBtn),
                                        const SizedBox(width: 8),
                                        Expanded(child: importBtn),
                                      ],
                                    ),
                                    const SizedBox(height: 8),
                                    Row(
                                      children: [
                                        Expanded(child: repairBtn),
                                        const SizedBox(width: 8),
                                        Expanded(child: syncBtn),
                                      ],
                                    ),
                                  ],
                                );
                              }
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Zero-Result Search Gaps (Catalog Demand)',
                          style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 8),
                        if (overview.zeroResultSearches.isEmpty)
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 12),
                            child: Text('No zero-result user searches recorded yet.'),
                          )
                        else
                          ...overview.zeroResultSearches.map(
                            (q) => ListTile(
                              dense: true,
                              contentPadding: EdgeInsets.zero,
                              leading: Icon(Symbols.search_off, color: cs.error, size: 18),
                              title: Text('"${q.query}"'),
                              trailing: Chip(label: Text('${q.hits} misses')),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                const BehaviorIntelligencePanel(),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildCatalogTab(UserModel currentUser) {
    final catalogAsync = ref.watch(
      adminCatalogProvider((
        q: _catalogQuery,
        filterBy: _catalogFilter,
        sortBy: 'updated_desc',
        page: _catalogPage,
      )),
    );
    final filters = const [
      ('all', 'All'),
      ('custom', 'Custom'),
      ('missing_cover', 'Missing Cover'),
      ('missing_banner', 'Missing Banner'),
      ('releasing', 'Releasing'),
    ];
    final canWriteCatalog = currentUser.canManageCatalog;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: Row(
            children: [
              Expanded(
                child: AniTextField(
                  controller: _catalogSearchCtrl,
                  hintText: 'Search catalog by title or ID...',
                  prefixIcon: Symbols.search,
                  showClearButton: true,
                  onChanged: (v) {
                    if (v.isEmpty && _catalogQuery.isNotEmpty) {
                      setState(() {
                        _catalogQuery = '';
                        _catalogPage = 1;
                      });
                    }
                  },
                  onSubmitted: (v) => setState(() {
                    _catalogQuery = v.trim();
                    _catalogPage = 1;
                  }),
                ),
              ),
              const SizedBox(width: 8),
              AniButton.primary(
                onPressed: () => setState(() {
                  _catalogQuery = _catalogSearchCtrl.text.trim();
                  _catalogPage = 1;
                }),
                label: 'Search',
              ),
            ],
          ),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: Row(
            children: filters
                .map((f) => Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: AniFilterChip(
                        label: f.$2,
                        isSelected: _catalogFilter == f.$1,
                        onSelected: (_) => setState(() {
                          _catalogFilter = f.$1;
                          _catalogPage = 1;
                        }),
                      ),
                    ))
                .toList(),
          ),
        ),
        Expanded(
          child: catalogAsync.when(
            loading: () => const ShimmerAdminListSkeleton(hasThumbnail: true),
            error: (e, _) => ErrorStateWidget.fromError(
              error: e,
              subject: 'catalog items',
              compact: true,
              onRetry: () => ref.invalidate(adminCatalogProvider),
            ),
            data: (data) => Column(
              children: [
                if (canWriteCatalog && _selectedCatalogIds.isNotEmpty)
                  _bulkActionBanner(
                    count: _selectedCatalogIds.length,
                    label: 'anime title(s)',
                    onClear: () => setState(() => _selectedCatalogIds.clear()),
                    onDelete: () async {
                      final ok = await ref
                          .read(adminActionsProvider.notifier)
                          .bulkDeleteAnime(_selectedCatalogIds.toList());
                      if (!mounted) return;
                      if (ok) {
                        setState(() => _selectedCatalogIds.clear());
                      }
                      _reportActionResult(
                        ok,
                        'Bulk deleted selected anime titles',
                        'Bulk delete denied or failed',
                      );
                    },
                  ),
                Expanded(
                  child: ListView.separated(
                    padding: const EdgeInsets.all(16),
                    itemCount: data.items.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (ctx, idx) {
                      final a = data.items[idx];
                      final selected = _selectedCatalogIds.contains(a.id);
                      final scoreText = a.avgScore == null
                          ? '—'
                          : '${(a.avgScore! > 10.0 ? a.avgScore! / 10.0 : a.avgScore!).toStringAsFixed(1)}/10';
                      return Card(
                        child: ListTile(
                          leading: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (canWriteCatalog)
                                Checkbox(
                                  value: selected,
                                  onChanged: (_) => setState(() => _toggleSelection(_selectedCatalogIds, a.id)),
                                ),
                              a.coverImageLarge != null
                                  ? ClipRRect(
                                      borderRadius: BorderRadius.circular(6),
                                      child: CachedNetworkImage(
                                        imageUrl: a.coverImageLarge!,
                                        width: 38,
                                        height: 54,
                                        fit: BoxFit.cover,
                                        placeholder: (_, _) => Container(color: Colors.white10),
                                        errorWidget: (_, _, _) => const Icon(Symbols.movie),
                                      ),
                                    )
                                  : const Icon(Symbols.broken_image),
                            ],
                          ),
                          title: Row(
                            children: [
                              Expanded(
                                child: Text(a.displayTitle, maxLines: 1, overflow: TextOverflow.ellipsis),
                              ),
                              if (a.isCustom) ...[
                                const SizedBox(width: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: Theme.of(context).colorScheme.primaryContainer,
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: Text(
                                    'Custom',
                                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                                      color: Theme.of(context).colorScheme.onPrimaryContainer,
                                      fontWeight: FontWeight.bold,
                                      fontSize: 10,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          subtitle: Text(
                            '#${a.id} · ${a.format ?? 'TV'} · ${a.status ?? 'UNKNOWN'} · Score: $scoreText',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          trailing: canWriteCatalog
                              ? IconButton(
                                  tooltip: 'Edit / Delete',
                                  icon: const Icon(Symbols.edit),
                                  onPressed: () async {
                                    final result = await showAniDialog<String>(
                                      context: context,
                                      builder: (_) => EditAnimeSheet(anime: a),
                                    );
                                    if (!mounted) return;
                                    if (result == 'updated') {
                                      _showSnack('Updated ${a.displayTitle}');
                                    } else if (result == 'deleted') {
                                      _showSnack('Deleted ${a.displayTitle}');
                                    }
                                  },
                                )
                              : null,
                        ),
                      );
                    },
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          'Page ${data.page} of ${data.totalPages} (${data.total} titles)',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          AniButton.outline(
                            onPressed: _catalogPage > 1
                                ? () => setState(() => _catalogPage--)
                                : null,
                            label: 'Prev',
                            size: AniButtonSize.small,
                          ),
                          const SizedBox(width: 8),
                          AniButton.outline(
                            onPressed: _catalogPage < data.totalPages
                                ? () => setState(() => _catalogPage++)
                                : null,
                            label: 'Next',
                            size: AniButtonSize.small,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildCurationsTab(UserModel currentUser) {
    final curationsAsync = ref.watch(adminCurationsProvider);
    final theme = Theme.of(context);
    final canWriteCatalog = currentUser.canManageCatalog;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (canWriteCatalog) ...[
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Pin Anime to Discover Hero or Hall of Fame Podium',
                      style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 12),
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final isMobile = constraints.maxWidth < 640;
                        final surfaceDropdown = AniDropdown<String>(
                          value: _curationSurface,
                          width: isMobile ? double.infinity : 155,
                          prefixIcon: Symbols.layers,
                          items: const [
                            AniDropdownItem(value: 'hero', label: 'Discover Hero'),
                            AniDropdownItem(value: 'podium', label: 'HoF Podium'),
                            AniDropdownItem(value: 'collection', label: 'Collection'),
                          ],
                          onChanged: (v) => setState(() => _curationSurface = v),
                        );
                        final animeIdInput = AniTextField(
                          controller: _curationAnimeIdCtrl,
                          keyboardType: TextInputType.number,
                          hintText: 'Anime ID *',
                        );
                        final slotKeyInput = AniTextField(
                          controller: _curationSlotCtrl,
                          hintText: 'Slot Key',
                        );
                        final headlineInput = AniTextField(
                          controller: _curationTitleCtrl,
                          hintText: 'Custom Headline',
                        );
                        final saveBtn = AniButton.primary(
                          isFullWidth: isMobile,
                          onPressed: () async {
                            final animeId = int.tryParse(_curationAnimeIdCtrl.text.trim());
                            if (animeId == null || animeId <= 0) {
                              _showSnack('Enter a valid numeric Anime ID', error: true);
                              return;
                            }
                            final ok = await ref.read(adminActionsProvider.notifier).createCuration({
                              'surface': _curationSurface,
                              'slot_key': _curationSlotCtrl.text.trim().isEmpty
                                  ? 'slot_1'
                                  : _curationSlotCtrl.text.trim(),
                              'anime_id': animeId,
                              'priority': 1,
                              'custom_title': _curationTitleCtrl.text.trim().isEmpty
                                  ? null
                                  : _curationTitleCtrl.text.trim(),
                              'is_active': true,
                            });
                            if (!mounted) return;
                            if (ok) {
                              _curationAnimeIdCtrl.clear();
                              _curationTitleCtrl.clear();
                            }
                            _reportActionResult(ok, 'Editorial pin saved!', 'Failed to pin anime (check ID)');
                          },
                          icon: Symbols.push_pin,
                          label: 'Save Pin',
                        );

                        if (isMobile) {
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              surfaceDropdown,
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  Expanded(child: animeIdInput),
                                  const SizedBox(width: 10),
                                  Expanded(child: slotKeyInput),
                                ],
                              ),
                              const SizedBox(height: 10),
                              headlineInput,
                              const SizedBox(height: 12),
                              saveBtn,
                            ],
                          );
                        }

                        return Wrap(
                          spacing: 12,
                          runSpacing: 12,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            surfaceDropdown,
                            SizedBox(width: 120, child: animeIdInput),
                            SizedBox(width: 140, child: slotKeyInput),
                            SizedBox(width: 220, child: headlineInput),
                            saveBtn,
                          ],
                        );
                      },
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
          ],
          Text(
            'Active Editorial Pins',
            style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          curationsAsync.when(
            loading: () => const ShimmerAdminListSkeleton(
              itemCount: 4,
              hasThumbnail: true,
              shrinkWrap: true,
              padding: EdgeInsets.zero,
            ),
            error: (e, _) => ErrorStateWidget.fromError(
              error: e,
              subject: 'editorial curations',
              compact: true,
              onRetry: () => ref.invalidate(adminCurationsProvider),
            ),
            data: (items) {
              if (items.isEmpty) {
                return const Card(
                  child: Padding(
                    padding: EdgeInsets.all(20),
                    child: Text('No active editorial pins configured.'),
                  ),
                );
              }
              return Column(
                children: [
                  if (canWriteCatalog && _selectedCurationIds.isNotEmpty)
                    _bulkActionBanner(
                      count: _selectedCurationIds.length,
                      label: 'curation(s)',
                      onClear: () => setState(() => _selectedCurationIds.clear()),
                      onDelete: () async {
                        final ok = await ref
                            .read(adminActionsProvider.notifier)
                            .bulkDeleteCurations(_selectedCurationIds.toList());
                        if (!mounted) return;
                        if (ok) {
                          setState(() => _selectedCurationIds.clear());
                        }
                        _reportActionResult(ok, 'Bulk removed selected curations', 'Bulk remove failed');
                      },
                    ),
                  ...items.map((c) => Card(
                        child: ListTile(
                          leading: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (canWriteCatalog)
                                Checkbox(
                                  value: _selectedCurationIds.contains(c.id),
                                  onChanged: (_) => setState(() => _toggleSelection(_selectedCurationIds, c.id)),
                                ),
                              Chip(label: Text(c.surface.toUpperCase())),
                            ],
                          ),
                          title: Text(c.customTitle ?? c.animeTitle),
                          subtitle: Text('Slot: ${c.slotKey} · Anime #${c.animeId}'),
                          trailing: canWriteCatalog
                              ? IconButton(
                                  tooltip: 'Remove editorial pin',
                                  icon: const Icon(Symbols.delete_outline),
                                  onPressed: () async {
                                    final confirmed = await AniDialog.confirm(
                                      context: context,
                                      icon: Symbols.delete_outline,
                                      title: 'Remove Editorial Pin',
                                      message: 'Remove "${c.customTitle ?? c.animeTitle}" from ${c.surface.toUpperCase()} (${c.slotKey})?',
                                      confirmLabel: 'Remove',
                                      isDestructive: true,
                                    );
                                    if (!confirmed || !mounted) return;
                                    final ok = await ref
                                        .read(adminActionsProvider.notifier)
                                        .deleteCuration(c.id);
                                    _reportActionResult(ok, 'Removed editorial pin', 'Failed to remove pin');
                                  },
                                )
                              : null,
                        ),
                      )),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildUsersRatingsTab(UserModel currentUser) {
    final usersAsync = ref.watch(adminUsersProvider(_userSearch));
    final ratingsAsync = ref.watch(adminRatingsProvider(_userSearch));
    final catalog = ref.watch(adminPermissionsCatalogProvider).valueOrNull;
    const roles = ['user', 'analyst', 'moderator', 'catalog_editor', 'admin', 'super_admin'];
    final canManageUsers = currentUser.isSuperAdmin;
    final canModerate = currentUser.canModerate;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final isMobile = constraints.maxWidth < 640;
              final segmented = SegmentedButton<bool>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(value: false, label: Text('Users & RBAC')),
                  ButtonSegment(value: true, label: Text('Ratings Moderation')),
                ],
                selected: {_showRatingsTab},
                onSelectionChanged: (s) => setState(() => _showRatingsTab = s.first),
              );
              final searchField = TextField(
                controller: _userSearchCtrl,
                decoration: const InputDecoration(
                  hintText: 'Filter users or anime titles...',
                  prefixIcon: Icon(Symbols.search),
                  isDense: true,
                ),
                onSubmitted: (v) => setState(() => _userSearch = v.trim()),
              );
              final filterBtn = AniButton.tonal(
                onPressed: () => setState(() => _userSearch = _userSearchCtrl.text.trim()),
                label: 'Filter',
              );
              final createUserBtn = canManageUsers
                  ? AniButton.primary(
                      isFullWidth: isMobile,
                      onPressed: () => _showCreateUserDialog(catalog),
                      icon: Symbols.person_add,
                      label: 'Create User',
                    )
                  : null;

              if (isMobile) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(width: double.infinity, child: segmented),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(child: searchField),
                        const SizedBox(width: 8),
                        filterBtn,
                      ],
                    ),
                    if (createUserBtn != null) ...[
                      const SizedBox(height: 10),
                      createUserBtn,
                    ],
                  ],
                );
              }

              return Wrap(
                spacing: 10,
                runSpacing: 10,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: segmented,
                  ),
                  ConstrainedBox(
                    constraints: const BoxConstraints(minWidth: 200, maxWidth: 320),
                    child: searchField,
                  ),
                  filterBtn,
                  ?createUserBtn,
                ],
              );
            },
          ),
        ),
        if (!_showRatingsTab && canManageUsers && _selectedUserIds.isNotEmpty)
          _bulkActionBanner(
            count: _selectedUserIds.length,
            label: 'user(s)',
            onClear: () => setState(() => _selectedUserIds.clear()),
            extraActions: [
              AniButton.outline(
                onPressed: () async {
                  final confirmed = await AniDialog.confirm(
                    context: context,
                    icon: Symbols.block,
                    title: 'Suspend Selected Users',
                    message: 'Suspend ${_selectedUserIds.length} selected user account(s)?',
                    confirmLabel: 'Suspend',
                    isDestructive: true,
                  );
                  if (!confirmed || !mounted) return;
                  final ok = await ref
                      .read(adminActionsProvider.notifier)
                      .bulkUserAction(_selectedUserIds.toList(), 'suspend');
                  if (!mounted) return;
                  if (ok) {
                    setState(() => _selectedUserIds.clear());
                  }
                  _reportActionResult(ok, 'Suspended selected users', 'Bulk suspend denied');
                },
                label: 'Suspend',
                size: AniButtonSize.small,
              ),
            ],
            onDelete: () async {
              final ok = await ref
                  .read(adminActionsProvider.notifier)
                  .bulkUserAction(_selectedUserIds.toList(), 'delete');
              if (!mounted) return;
              if (ok) {
                setState(() => _selectedUserIds.clear());
              }
              _reportActionResult(ok, 'Deleted selected users', 'Bulk user delete denied');
            },
          ),
        if (_showRatingsTab && canModerate && _selectedRatingIds.isNotEmpty)
          _bulkActionBanner(
            count: _selectedRatingIds.length,
            label: 'rating(s)',
            onClear: () => setState(() => _selectedRatingIds.clear()),
            onDelete: () async {
              final ok = await ref
                  .read(adminActionsProvider.notifier)
                  .bulkDeleteRatings(_selectedRatingIds.toList());
              if (!mounted) return;
              if (ok) {
                setState(() => _selectedRatingIds.clear());
              }
              _reportActionResult(ok, 'Bulk deleted selected ratings', 'Bulk delete denied');
            },
          ),
        Expanded(
          child: !_showRatingsTab
              ? usersAsync.when(
                  loading: () => const ShimmerAdminListSkeleton(),
                  error: (e, _) => ErrorStateWidget.fromError(
                    error: e,
                    subject: 'users',
                    compact: true,
                    onRetry: () => ref.invalidate(adminUsersProvider),
                  ),
                  data: (users) => ListView.separated(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    itemCount: users.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (_, idx) {
                      final u = users[idx];
                      final canToggleStatus = canModerate &&
                          u.id != currentUser.id &&
                          (canManageUsers || (u.role != 'admin' && u.role != 'super_admin'));
                      final actionWrap = Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          if (canManageUsers)
                            DropdownButton<String>(
                              value: roles.contains(u.role) ? u.role : 'user',
                              items: roles
                                  .map((r) => DropdownMenuItem(value: r, child: Text(r)))
                                  .toList(),
                              onChanged: u.id == currentUser.id
                                  ? null
                                  : (newRole) async {
                                      if (newRole == null || newRole == u.role) return;
                                      final confirmed = await AniDialog.confirm(
                                        context: context,
                                        icon: Symbols.admin_panel_settings,
                                        title: 'Change User Role',
                                        message: 'Change ${u.username} from "${u.role}" to "$newRole"?',
                                        confirmLabel: 'Update Role',
                                      );
                                      if (!confirmed || !mounted) return;
                                      final ok = await ref
                                          .read(adminActionsProvider.notifier)
                                          .updateUserRole(u.id, newRole);
                                      _reportActionResult(ok, 'Updated ${u.username} → $newRole', 'Role update denied');
                                    },
                            )
                          else
                            Chip(label: Text(u.role)),
                          if (canManageUsers)
                            AniButton.outline(
                              icon: Symbols.key,
                              label: 'Permissions',
                              size: AniButtonSize.small,
                              onPressed: () => _showEditPermissionsDialog(u, catalog),
                            ),
                          if (canToggleStatus)
                            AniButton.outline(
                              size: AniButtonSize.small,
                              customColor: u.isActive ? Theme.of(context).colorScheme.error : null,
                              onPressed: () async {
                                final nextActive = !u.isActive;
                                final confirmed = await AniDialog.confirm(
                                  context: context,
                                  icon: nextActive ? Symbols.check_circle : Symbols.block,
                                  title: nextActive ? 'Activate User' : 'Suspend User',
                                  message: '${nextActive ? 'Reactivate' : 'Suspend'} account "${u.username}"?',
                                  confirmLabel: nextActive ? 'Activate' : 'Suspend',
                                  isDestructive: !nextActive,
                                );
                                if (!confirmed || !mounted) return;
                                final ok = await ref
                                    .read(adminActionsProvider.notifier)
                                    .updateUserStatus(u.id, nextActive);
                                _reportActionResult(
                                  ok,
                                  '${u.username} ${nextActive ? 'activated' : 'suspended'}',
                                  'Action denied',
                                );
                              },
                              label: u.isActive ? 'Suspend' : 'Activate',
                            ),
                        ],
                      );
                      final infoCol = Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${u.username} (${u.email})',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${u.watchlistCount} watchlist · ${u.ratingsCount} ratings · ${u.isActive ? 'Active' : 'Suspended'} · ${u.permissions.length} perms${u.hasCustomPermissions ? ' (custom)' : ''}',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      );
                      return Card(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                          child: LayoutBuilder(
                            builder: (context, constraints) {
                              final narrow = constraints.maxWidth < 700;
                              if (narrow) {
                                return Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        if (canManageUsers)
                                          Checkbox(
                                            value: _selectedUserIds.contains(u.id),
                                            onChanged: (_) =>
                                                setState(() => _toggleSelection(_selectedUserIds, u.id)),
                                          ),
                                        Expanded(child: infoCol),
                                      ],
                                    ),
                                    const SizedBox(height: 8),
                                    actionWrap,
                                  ],
                                );
                              }
                              return Row(
                                children: [
                                  if (canManageUsers)
                                    Checkbox(
                                      value: _selectedUserIds.contains(u.id),
                                      onChanged: (_) =>
                                          setState(() => _toggleSelection(_selectedUserIds, u.id)),
                                    ),
                                  Expanded(child: infoCol),
                                  const SizedBox(width: 12),
                                  actionWrap,
                                ],
                              );
                            },
                          ),
                        ),
                      );
                    },
                  ),
                )
              : ratingsAsync.when(
                  loading: () => const ShimmerAdminListSkeleton(),
                  error: (e, _) => ErrorStateWidget.fromError(
                    error: e,
                    subject: 'ratings',
                    compact: true,
                    onRetry: () => ref.invalidate(adminRatingsProvider),
                  ),
                  data: (ratings) => ListView.separated(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    itemCount: ratings.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (_, idx) {
                      final r = ratings[idx];
                      return Card(
                        child: ListTile(
                          leading: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (canModerate)
                                Checkbox(
                                  value: _selectedRatingIds.contains(r.id),
                                  onChanged: (_) =>
                                      setState(() => _toggleSelection(_selectedRatingIds, r.id)),
                                ),
                              Chip(label: Text('${r.rating.toStringAsFixed(1)}/10')),
                            ],
                          ),
                          title: Text(r.animeTitle, maxLines: 1, overflow: TextOverflow.ellipsis),
                          subtitle: Text('By ${r.username} · ${r.createdAt}'),
                          trailing: canModerate
                              ? IconButton(
                                  tooltip: 'Delete abusive rating',
                                  icon: const Icon(Symbols.delete),
                                  onPressed: () async {
                                    final confirmed = await AniDialog.confirm(
                                      context: context,
                                      icon: Symbols.delete,
                                      title: 'Delete Rating',
                                      message: 'Permanently remove ${r.username}\'s rating (${r.rating.toStringAsFixed(1)}/10) for "${r.animeTitle}"?',
                                      confirmLabel: 'Delete',
                                      isDestructive: true,
                                    );
                                    if (!confirmed || !mounted) return;
                                    final ok = await ref
                                        .read(adminActionsProvider.notifier)
                                        .deleteRating(r.id);
                                    _reportActionResult(ok, 'Removed rating #${r.id}', 'Failed to remove rating');
                                  },
                                )
                              : null,
                        ),
                      );
                    },
                  ),
                ),
        ),
      ],
    );
  }

  Widget _buildFeatureFlagsTab(UserModel currentUser) {
    final settingsAsync = ref.watch(adminSettingsProvider);
    final theme = Theme.of(context);
    final canEdit = currentUser.isSuperAdmin;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Banner
          Card(
            color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(color: theme.colorScheme.outlineVariant.withValues(alpha: 0.4)),
            ),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primary.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(Symbols.toggle_on, color: theme.colorScheme.primary, size: 28),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Dynamic Feature Flags & Module Toggles',
                          style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          canEdit
                              ? 'Toggle live application features, navigation pages, discover carousels, and detail modules in real-time.'
                              : 'Feature flag runtime state (Read-Only: Super Admin required to toggle).',
                          style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),

          // Search & Filter controls
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: 260,
                child: TextField(
                  controller: _flagsSearchCtrl,
                  decoration: InputDecoration(
                    prefixIcon: const Icon(Symbols.search, size: 20),
                    hintText: 'Search flags...',
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                    suffixIcon: _flagsSearch.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Symbols.close, size: 18),
                            onPressed: () {
                              _flagsSearchCtrl.clear();
                              setState(() => _flagsSearch = '');
                            },
                          )
                        : null,
                  ),
                  onChanged: (val) => setState(() => _flagsSearch = val.toLowerCase().trim()),
                ),
              ),
              FilterChip(
                label: const Text('All'),
                selected: _flagsCategory == 'all',
                onSelected: (_) => setState(() => _flagsCategory = 'all'),
              ),
              FilterChip(
                avatar: const Icon(Symbols.settings, size: 16),
                label: const Text('Core System'),
                selected: _flagsCategory == 'core',
                onSelected: (_) => setState(() => _flagsCategory = 'core'),
              ),
              FilterChip(
                avatar: const Icon(Symbols.tab, size: 16),
                label: const Text('App Pages'),
                selected: _flagsCategory == 'pages',
                onSelected: (_) => setState(() => _flagsCategory = 'pages'),
              ),
              FilterChip(
                avatar: const Icon(Symbols.view_carousel, size: 16),
                label: const Text('Discover Sections'),
                selected: _flagsCategory == 'discover_sections',
                onSelected: (_) => setState(() => _flagsCategory = 'discover_sections'),
              ),
              FilterChip(
                avatar: const Icon(Symbols.widgets, size: 16),
                label: const Text('Detail Features'),
                selected: _flagsCategory == 'detail_features',
                onSelected: (_) => setState(() => _flagsCategory = 'detail_features'),
              ),
            ],
          ),
          const SizedBox(height: 16),

          settingsAsync.when(
            loading: () => const ShimmerAdminListSkeleton(itemCount: 6),
            error: (e, _) => ErrorStateWidget.fromError(
              error: e,
              subject: 'feature flags',
              compact: true,
              onRetry: () => ref.invalidate(adminSettingsProvider),
            ),
            data: (allSettings) {
              final filtered = allSettings.where((s) {
                final matchCat = _flagsCategory == 'all' || s.category == _flagsCategory;
                final matchQuery = _flagsSearch.isEmpty ||
                    s.key.toLowerCase().contains(_flagsSearch) ||
                    (s.description?.toLowerCase().contains(_flagsSearch) ?? false);
                return matchCat && matchQuery;
              }).toList();

              if (filtered.isEmpty) {
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 40),
                    child: Column(
                      children: [
                        Icon(Symbols.search_off, size: 48, color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.5)),
                        const SizedBox(height: 12),
                        Text(
                          'No feature flags match your filter',
                          style: theme.textTheme.titleSmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                );
              }

              final activeCount = filtered.where((s) => s.value == true).length;

              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Showing ${filtered.length} flags ($activeCount enabled)',
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontWeight: FontWeight.w600,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      if (canEdit)
                        Row(
                          children: [
                            TextButton.icon(
                              icon: const Icon(Symbols.check_circle, size: 16),
                              label: const Text('Enable All Visible'),
                              onPressed: () async {
                                final boolMap = <String, dynamic>{};
                                for (final f in filtered) {
                                  if (f.value is bool) boolMap[f.key] = true;
                                }
                                if (boolMap.isNotEmpty) {
                                  final ok = await ref.read(adminActionsProvider.notifier).bulkUpdateSettings(boolMap);
                                  _reportActionResult(ok, 'Enabled ${boolMap.length} flags', 'Bulk update failed');
                                }
                              },
                            ),
                            const SizedBox(width: 8),
                            TextButton.icon(
                              icon: const Icon(Symbols.cancel, size: 16),
                              label: const Text('Disable All Visible'),
                              onPressed: () async {
                                final boolMap = <String, dynamic>{};
                                for (final f in filtered) {
                                  if (f.value is bool && f.key != 'maintenance_mode') {
                                    boolMap[f.key] = false;
                                  }
                                }
                                if (boolMap.isNotEmpty) {
                                  final ok = await ref.read(adminActionsProvider.notifier).bulkUpdateSettings(boolMap);
                                  _reportActionResult(ok, 'Disabled ${boolMap.length} flags', 'Bulk update failed');
                                }
                              },
                            ),
                          ],
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  ListView.separated(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: filtered.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final item = filtered[index];
                      final isBool = item.value is bool;
                      final isEnabled = item.value == true;

                      Color catColor;
                      switch (item.category) {
                        case 'pages':
                          catColor = Colors.purple;
                          break;
                        case 'discover_sections':
                          catColor = Colors.teal;
                          break;
                        case 'detail_features':
                          catColor = Colors.amber;
                          break;
                        default:
                          catColor = theme.colorScheme.primary;
                      }

                      return Card(
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                          side: BorderSide(
                            color: isEnabled
                                ? catColor.withValues(alpha: 0.35)
                                : theme.colorScheme.outlineVariant.withValues(alpha: 0.3),
                          ),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                          decoration: BoxDecoration(
                                            color: catColor.withValues(alpha: 0.12),
                                            borderRadius: BorderRadius.circular(6),
                                            border: Border.all(color: catColor.withValues(alpha: 0.3)),
                                          ),
                                          child: Text(
                                            item.category.toUpperCase().replaceAll('_', ' '),
                                            style: TextStyle(
                                              fontSize: 10,
                                              fontWeight: FontWeight.bold,
                                              color: catColor,
                                              letterSpacing: 0.5,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Text(
                                            item.key,
                                            style: const TextStyle(
                                              fontFamily: 'monospace',
                                              fontWeight: FontWeight.w600,
                                              fontSize: 13,
                                            ),
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                      ],
                                    ),
                                    if (item.description != null && item.description!.isNotEmpty) ...[
                                      const SizedBox(height: 6),
                                      Text(
                                        item.description!,
                                        style: theme.textTheme.bodySmall?.copyWith(
                                          color: theme.colorScheme.onSurfaceVariant,
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                              const SizedBox(width: 12),
                              if (isBool)
                                Switch.adaptive(
                                  value: isEnabled,
                                  activeTrackColor: catColor.withValues(alpha: 0.5),
                                  activeThumbColor: catColor,
                                  onChanged: canEdit
                                      ? (newVal) async {
                                          final ok = await ref
                                              .read(adminActionsProvider.notifier)
                                              .updateSetting(item.key, newVal);
                                          _reportActionResult(
                                            ok,
                                            '${item.key} turned ${newVal ? "ON" : "OFF"}',
                                            'Setting change denied',
                                          );
                                        }
                                      : null,
                                )
                              else
                                Text(
                                  item.value.toString(),
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    color: theme.colorScheme.primary,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildGovernanceTab(UserModel currentUser) {
    final settingsAsync = ref.watch(adminSettingsProvider);
    final auditAsync = ref.watch(adminAuditLogsProvider);
    final syncAsync = ref.watch(syncLogsProvider);
    final theme = Theme.of(context);
    final canEditSettings = currentUser.isSuperAdmin;
    final canTriggerSync = currentUser.canManageCatalog;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                canEditSettings
                    ? 'Runtime Feature Flags'
                    : 'Runtime Feature Flags (Read-Only)',
                style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
              ),
              OutlinedButton.icon(
                icon: const Icon(Symbols.toggle_on, size: 18),
                label: const Text('Advanced Flags Studio'),
                onPressed: () => setState(() => _activeSection = _AdminSection.flags),
              ),
            ],
          ),
          const SizedBox(height: 8),
          settingsAsync.when(
            loading: () => const ShimmerAdminListSkeleton(
              itemCount: 4,
              shrinkWrap: true,
              padding: EdgeInsets.zero,
            ),
            error: (e, _) => ErrorStateWidget.fromError(
              error: e,
              subject: 'runtime settings',
              compact: true,
              onRetry: () => ref.invalidate(adminSettingsProvider),
            ),
            data: (settings) => Card(
              child: Column(
                children: settings
                    .map(
                      (s) => SwitchListTile(
                        title: Text(s.key),
                        subtitle: Text(
                          canEditSettings
                              ? (s.description ?? '')
                              : '${s.description ?? ''} (Super Admin required)'.trim(),
                        ),
                        value: s.value == true,
                        onChanged: canEditSettings && s.value is bool
                            ? (val) async {
                                final ok = await ref
                                    .read(adminActionsProvider.notifier)
                                    .updateSetting(s.key, val);
                                _reportActionResult(ok, 'Updated ${s.key}', 'Setting change denied');
                              }
                            : null,
                      ),
                    )
                    .toList(),
              ),
            ),
          ),
          const SizedBox(height: 20),
          if (canTriggerSync) ...[
            Text(
              'Targeted Sync Workers',
              style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            LayoutBuilder(
              builder: (context, constraints) {
                final isMobile = constraints.maxWidth < 600;
                final jobs = ['all', 'trending', 'airing', 'metadata'];
                Widget buildSyncBtn(String job) {
                  return AniButton.outline(
                    isFullWidth: isMobile,
                    size: AniButtonSize.small,
                    onPressed: () async {
                      final confirmed = await AniDialog.confirm(
                        context: context,
                        icon: Symbols.sync,
                        title: 'Trigger Sync ($job)',
                        message: 'Start background sync job "$job" now?',
                        confirmLabel: 'Start Sync',
                      );
                      if (!confirmed || !mounted) return;
                      final ok = await ref
                          .read(adminActionsProvider.notifier)
                          .triggerSync(job: job);
                      _reportActionResult(ok, 'Sync ($job) started', 'Sync failed');
                    },
                    label: 'Sync: $job',
                  );
                }

                if (isMobile) {
                  return Column(
                    children: [
                      Row(
                        children: [
                          Expanded(child: buildSyncBtn(jobs[0])),
                          const SizedBox(width: 8),
                          Expanded(child: buildSyncBtn(jobs[1])),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(child: buildSyncBtn(jobs[2])),
                          const SizedBox(width: 8),
                          Expanded(child: buildSyncBtn(jobs[3])),
                        ],
                      ),
                    ],
                  );
                }

                return Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: jobs.map((job) => buildSyncBtn(job)).toList(),
                );
              },
            ),
            const SizedBox(height: 12),
          ] else ...[
            Text(
              'Sync Worker History',
              style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
          ],
          syncAsync.when(
            loading: () => const ShimmerAdminListSkeleton(
              itemCount: 4,
              shrinkWrap: true,
              padding: EdgeInsets.zero,
            ),
            error: (e, _) => ErrorStateWidget.fromError(
              error: e,
              subject: 'sync logs',
              compact: true,
              onRetry: () => ref.invalidate(syncLogsProvider),
            ),
            data: (logs) => Card(
              child: Column(
                children: logs
                    .take(8)
                    .map((l) => ListTile(
                          dense: true,
                          title: Text('${l.jobName} · ${l.itemsSynced} items'),
                          subtitle: Text(l.errorMsg ?? l.startedAt),
                          trailing: Chip(label: Text(l.status)),
                        ))
                    .toList(),
              ),
            ),
          ),
          const SizedBox(height: 20),
          Text(
            'Recent Administrative Audit Trail',
            style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          auditAsync.when(
            loading: () => const ShimmerAdminListSkeleton(
              itemCount: 5,
              shrinkWrap: true,
              padding: EdgeInsets.zero,
            ),
            error: (e, _) => ErrorStateWidget.fromError(
              error: e,
              subject: 'audit trail',
              compact: true,
              onRetry: () => ref.invalidate(adminAuditLogsProvider),
            ),
            data: (audits) => Card(
              child: Column(
                children: audits
                    .take(15)
                    .map((a) => ListTile(
                          dense: true,
                          leading: Chip(label: Text(a.action)),
                          title: Text(a.summary),
                          subtitle: Text('${a.actorUsername} · ${a.targetType}#${a.targetId ?? ''} · ${a.createdAt}'),
                        ))
                    .toList(),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _metricCard({
    required String title,
    required String value,
    required String sub,
    required IconData icon,
    required Color color,
    double? width,
  }) {
    final theme = Theme.of(context);
    final isMobile = AppBreakpoints.isMobile(context);
    return SizedBox(
      width: width ?? (isMobile ? double.infinity : 240),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Icon(icon, color: color, size: 20),
                ],
              ),
              const SizedBox(height: 8),
              Text(value, style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold)),
              const SizedBox(height: 4),
              Text(sub, style: theme.textTheme.bodySmall),
            ],
          ),
        ),
      ),
    );
  }

  void _toggleSelection(Set<int> set, int id) {
    if (set.contains(id)) {
      set.remove(id);
    } else {
      set.add(id);
    }
  }

  String _generateStrongPassword() {
    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz23456789!@#\$%&*';
    final rng = Random.secure();
    return List.generate(14, (_) => chars[rng.nextInt(chars.length)]).join();
  }

  Widget _bulkActionBanner({
    required int count,
    required String label,
    required VoidCallback onClear,
    required Future<void> Function() onDelete,
    List<Widget> extraActions = const [],
  }) {
    final cs = Theme.of(context).colorScheme;
    final isMobile = AppBreakpoints.isMobile(context);

    final deleteBtn = AniButton.primary(
      customColor: cs.error,
      icon: Symbols.delete,
      label: 'Bulk Delete ($count)',
      size: AniButtonSize.small,
      isFullWidth: isMobile,
      onPressed: () async {
        final confirmed = await AniDialog.confirm(
          context: context,
          icon: Symbols.delete,
          title: 'Delete $count $label?',
          message: 'This action permanently removes the selected records.',
          confirmLabel: 'Delete',
          isDestructive: true,
        );
        if (confirmed && mounted) {
          await onDelete();
        }
      },
    );

    if (isMobile) {
      return Container(
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: cs.primaryContainer.withValues(alpha: 0.45),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: cs.primary.withValues(alpha: 0.35)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '$count $label selected',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                AniButton.ghost(
                  onPressed: onClear,
                  label: 'Clear',
                  size: AniButtonSize.small,
                ),
              ],
            ),
            if (extraActions.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(spacing: 8, runSpacing: 8, children: extraActions),
            ],
            const SizedBox(height: 10),
            deleteBtn,
          ],
        ),
      );
    }

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: cs.primaryContainer.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: cs.primary.withValues(alpha: 0.35)),
      ),
      child: Wrap(
        spacing: 10,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            '$count $label selected',
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          AniButton.ghost(
            onPressed: onClear,
            label: 'Clear',
            size: AniButtonSize.small,
          ),
          ...extraActions,
          deleteBtn,
        ],
      ),
    );
  }

  Future<void> _showCreateUserDialog(AdminPermissionsCatalogModel? catalog) async {
    final emailCtrl = TextEditingController();
    final usernameCtrl = TextEditingController();
    final passwordCtrl = TextEditingController(text: _generateStrongPassword());
    const roles = ['user', 'analyst', 'moderator', 'catalog_editor', 'admin', 'super_admin'];
    var selectedRole = 'user';
    var isActive = true;
    var isVerified = true;
    var customPerms = <String>{...(catalog?.roleDefaults['user'] ?? const <String>[])};
    var useCustom = false;
    var saving = false;

    await showAniDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AniDialog(
          icon: Symbols.person_add,
          title: 'Create User & Permissions',
          maxWidth: 540,
          actions: [
            AniButton.ghost(
              onPressed: saving ? null : () => Navigator.pop(ctx),
              label: 'Cancel',
            ),
            AniButton.primary(
              isLoading: saving,
              onPressed: saving
                  ? null
                  : () async {
                      final email = emailCtrl.text.trim();
                      final username = usernameCtrl.text.trim();
                      final password = passwordCtrl.text;
                      if (email.isEmpty || !email.contains('@') || username.length < 3 || password.length < 8) {
                        AniToast.warning(
                          ctx,
                          'Enter a valid email, 3+ char username, and 8+ char password',
                        );
                        return;
                      }
                      setModalState(() => saving = true);
                      final ok = await ref.read(adminActionsProvider.notifier).createUser({
                        'email': email,
                        'username': username,
                        'password': password,
                        'role': selectedRole,
                        'is_active': isActive,
                        'is_verified': isVerified,
                        'permissions': useCustom ? customPerms.toList() : null,
                      });
                      if (!ctx.mounted) return;
                      setModalState(() => saving = false);
                      if (ok) {
                        Navigator.pop(ctx);
                        _showSnack('Created user $username');
                      } else {
                        _reportActionResult(
                          false,
                          '',
                          'Failed to create user (check email/username/password)',
                        );
                      }
                    },
              label: saving ? 'Creating...' : 'Create User',
            ),
          ],
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: emailCtrl,
                  decoration: const InputDecoration(labelText: 'Email *', isDense: true),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: usernameCtrl,
                  decoration: const InputDecoration(labelText: 'Username *', isDense: true),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: passwordCtrl,
                        decoration: const InputDecoration(labelText: 'Initial Password *', isDense: true),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton(
                      tooltip: 'Generate password',
                      icon: const Icon(Symbols.refresh),
                      onPressed: () => setModalState(() => passwordCtrl.text = _generateStrongPassword()),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: selectedRole,
                  decoration: const InputDecoration(labelText: 'Base Role Preset', isDense: true),
                  items: roles.map((r) => DropdownMenuItem(value: r, child: Text(r))).toList(),
                  onChanged: (v) {
                    if (v == null) return;
                    setModalState(() {
                      selectedRole = v;
                      useCustom = false;
                      customPerms = {...(catalog?.roleDefaults[v] ?? const <String>[])};
                    });
                  },
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 12,
                  runSpacing: 8,
                  children: [
                    AniFilterChip(
                      label: 'Active',
                      isSelected: isActive,
                      onSelected: (v) => setModalState(() => isActive = v),
                    ),
                    AniFilterChip(
                      label: 'Email Verified',
                      isSelected: isVerified,
                      onSelected: (v) => setModalState(() => isVerified = v),
                    ),
                  ],
                ),
                if (catalog != null) ...[
                  const SizedBox(height: 12),
                  const Text('Permissions', style: TextStyle(fontWeight: FontWeight.w700)),
                  for (final perm in catalog.permissions)
                    CheckboxListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      value: selectedRole == 'super_admin' || customPerms.contains(perm.key),
                      title: Text(perm.label, style: const TextStyle(fontSize: 13)),
                      subtitle: Text(perm.description, style: const TextStyle(fontSize: 11)),
                      onChanged: selectedRole == 'super_admin'
                          ? null
                          : (checked) {
                              setModalState(() {
                                useCustom = true;
                                if (checked == true) {
                                  customPerms.add(perm.key);
                                } else {
                                  customPerms.remove(perm.key);
                                }
                              });
                            },
                    ),
                ],
              ],
            ),
          ),
        ),
      ),
    ).whenComplete(() {
      emailCtrl.dispose();
      usernameCtrl.dispose();
      passwordCtrl.dispose();
    });
  }

  Future<void> _showEditPermissionsDialog(
    AdminUserItemModel user,
    AdminPermissionsCatalogModel? catalog,
  ) async {
    if (catalog == null) {
      _showSnack('Permissions catalog not loaded yet', error: true);
      return;
    }
    var selected = <String>{...user.permissions};
    var saving = false;

    await showAniDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AniDialog(
          icon: Symbols.key,
          title: 'Permissions · ${user.username} (${user.role})',
          maxWidth: 520,
          actions: [
            if (user.role != 'super_admin')
              AniButton.ghost(
                onPressed: saving
                    ? null
                    : () async {
                        setModalState(() => saving = true);
                        final ok = await ref
                            .read(adminActionsProvider.notifier)
                            .updateUserPermissions(user.id, null);
                        if (!ctx.mounted) return;
                        Navigator.pop(ctx);
                        _reportActionResult(
                          ok,
                          'Reset ${user.username} permissions to role defaults',
                          'Failed to reset permissions',
                        );
                      },
                label: 'Reset Defaults',
              ),
            AniButton.ghost(
              onPressed: saving ? null : () => Navigator.pop(ctx),
              label: 'Cancel',
            ),
            AniButton.primary(
              isLoading: saving,
              onPressed: saving || user.role == 'super_admin'
                  ? null
                  : () async {
                      setModalState(() => saving = true);
                      final ok = await ref
                          .read(adminActionsProvider.notifier)
                          .updateUserPermissions(user.id, selected.toList());
                      if (!ctx.mounted) return;
                      Navigator.pop(ctx);
                      _reportActionResult(
                        ok,
                        'Saved permissions for ${user.username}',
                        'Failed to update permissions',
                      );
                    },
              label: 'Save',
            ),
          ],
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final perm in catalog.permissions)
                  CheckboxListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    value: user.role == 'super_admin' || selected.contains(perm.key),
                    title: Text(perm.label, style: const TextStyle(fontSize: 13)),
                    subtitle: Text(perm.description, style: const TextStyle(fontSize: 11)),
                    onChanged: user.role == 'super_admin'
                        ? null
                        : (checked) {
                            setModalState(() {
                              if (checked == true) {
                                selected.add(perm.key);
                              } else {
                                selected.remove(perm.key);
                              }
                            });
                          },
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
