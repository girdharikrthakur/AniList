import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/theme/app_transitions.dart';
import 'package:anitrack/core/theme/theme_provider.dart';
import 'package:anitrack/features/admin/providers/admin_provider.dart';
import 'package:anitrack/features/admin/screens/add_custom_anime_screen.dart';
import 'package:anitrack/features/admin/screens/import_anime_screen.dart';
import 'package:anitrack/features/admin/widgets/admin_analytics_panel.dart';
import 'package:anitrack/features/admin/widgets/admin_audit_panel.dart';
import 'package:anitrack/features/admin/widgets/admin_catalog_panel.dart';
import 'package:anitrack/features/admin/widgets/admin_command_palette.dart';
import 'package:anitrack/features/admin/widgets/admin_curations_panel.dart';
import 'package:anitrack/features/admin/widgets/admin_discover_panel.dart';
import 'package:anitrack/features/admin/widgets/admin_icons.dart';
import 'package:anitrack/features/admin/widgets/admin_overview_panel.dart';
import 'package:anitrack/features/admin/widgets/admin_posts_panel.dart';
import 'package:anitrack/features/admin/widgets/admin_reports_panel.dart';
import 'package:anitrack/features/admin/widgets/admin_settings_panel.dart';
import 'package:anitrack/features/admin/widgets/admin_sync_panel.dart';
import 'package:anitrack/features/admin/widgets/admin_telemetry_security_panel.dart';
import 'package:anitrack/features/admin/widgets/admin_tournaments_panel.dart';
import 'package:anitrack/features/admin/widgets/admin_ui.dart';
import 'package:anitrack/features/admin/widgets/admin_user_analytics_panel.dart';
import 'package:anitrack/features/admin/widgets/admin_users_panel.dart';
import 'package:anitrack/features/admin/widgets/creator_studio_panel.dart';
import 'package:anitrack/features/admin/widgets/service_verification_panel.dart';
import 'package:anitrack/features/admin/widgets/social_webhook_broadcaster_dialog.dart';
import 'package:anitrack/features/auth/models/user_model.dart';
import 'package:anitrack/features/auth/providers/auth_state_provider.dart';
import 'package:anitrack/shared/design_system/design_system.dart';
import 'package:anitrack/shared/widgets/error_state.dart';

enum _AdminSection {
  overview('Executive Overview', AdminIconKind.dashboard),
  analytics('Analytics & BI', AdminIconKind.analytics),
  catalog('Catalog Grid', AdminIconKind.catalog),
  discover('Discover Rails & Shelves', AdminIconKind.sliders),
  curations('Spotlights & Pins', AdminIconKind.spotlights),
  tournaments('Tournaments', AdminIconKind.trophy),
  posts('Feed & Post Studio', AdminIconKind.posts),
  contentStudio('Content Studio', AdminIconKind.contentStudio),
  users('Users & Permissions', AdminIconKind.users),
  userAnalytics('User & Telemetry Analytics', AdminIconKind.target),
  reports('Issue Reports', AdminIconKind.flag),
  sync('Sync & Backups', AdminIconKind.sync),
  services('Services Status', AdminIconKind.server),
  apiTelemetry('API Gateway Telemetry', AdminIconKind.activity),
  securityIncidents('Security Incident Flow', AdminIconKind.shield),
  audit('Audit Logs & Telemetry', AdminIconKind.audit),
  settings('System Settings', AdminIconKind.settings);

  final String label;
  final AdminIconKind icon;
  const _AdminSection(this.label, this.icon);
}

class AdminDashboardScreen extends ConsumerStatefulWidget {
  const AdminDashboardScreen({super.key});

  @override
  ConsumerState<AdminDashboardScreen> createState() => _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends ConsumerState<AdminDashboardScreen> {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  _AdminSection _activeSection = _AdminSection.overview;
  final Set<_AdminSection> _visitedSections = <_AdminSection>{_AdminSection.overview};
  bool _sidebarCollapsed = false;

  void _navigateTo(_AdminSection section) {
    setState(() {
      _activeSection = section;
      _visitedSections.add(section);
    });
  }

  List<_AdminSection> _visibleSectionsFor(UserModel user) {
    final role = user.normalizedRole;
    final isAdminOrSuper = role == 'admin' || role == 'super_admin';
    return [
      if (user.canViewAnalytics) _AdminSection.overview,
      if (user.canViewAnalytics) _AdminSection.analytics,
      if (user.canManageCatalog) _AdminSection.catalog,
      if (user.canManageCurations) _AdminSection.discover,
      if (user.canManageCurations) _AdminSection.curations,
      if (isAdminOrSuper || user.canManageCurations) _AdminSection.tournaments,
      if (user.canPublishPosts || user.canModerate) _AdminSection.posts,
      if (user.canManageCatalog || user.canPublishPosts) _AdminSection.contentStudio,
      if (user.canManageUsers) _AdminSection.users,
      if (user.canViewAnalytics) _AdminSection.userAnalytics,
      if (user.canManageReports) _AdminSection.reports,
      if (user.canTriggerSync) _AdminSection.sync,
      if (user.canReadSettings) _AdminSection.services,
      if (user.canViewAnalytics) _AdminSection.apiTelemetry,
      if (user.hasAnyPermission(const ['settings:read', 'users:manage', 'reports:manage']))
        _AdminSection.securityIncidents,
      if (user.hasAnyPermission(const ['settings:read', 'users:manage', 'reports:manage']))
        _AdminSection.audit,
      if (user.canReadSettings) _AdminSection.settings,
    ];
  }

  void _refreshAll(UserModel? user) {
    if (user == null || !user.isAdmin) return;
    if (user.canViewAnalytics) {
      ref.invalidate(adminAnalyticsProvider);
      ref.invalidate(adminBehaviorAnalyticsProvider);
      ref.invalidate(creatorOpportunitiesProvider);
      ref.invalidate(adminUserAnalyticsOverviewProvider);
      ref.invalidate(adminAutomatedInsightsProvider);
      ref.invalidate(adminApiEndpointsProvider);
      ref.invalidate(adminApiQueriesProvider);
    }
    ref.invalidate(adminDashboardProvider);
    ref.invalidate(adminCatalogProvider);
    ref.invalidate(adminCurationsProvider);
    ref.invalidate(adminHallOfFameProvider);
    ref.invalidate(adminTournamentsProvider);
    ref.invalidate(adminPostsProvider);
    if (user.canModerate) {
      ref.invalidate(adminUsersProvider);
      ref.invalidate(adminRatingsProvider);
      ref.invalidate(adminReportsProvider);
    }
    ref.invalidate(serviceVerificationOverviewProvider);
    ref.invalidate(serviceDeliveryLogsProvider);
    ref.invalidate(adminSourcesHealthProvider);
    ref.invalidate(adminSourceLogsProvider);
    ref.invalidate(adminBackupsProvider);
    ref.invalidate(adminSecurityIncidentsProvider);
    ref.invalidate(adminThreatActorsProvider);
    ref.invalidate(adminAuditLogsProvider);
    ref.invalidate(adminServerLogsProvider);
    ref.invalidate(adminSettingsProvider);
    ref.invalidate(syncLogsProvider);
    AniToast.info(context, 'Refreshed Control Plane telemetry');
  }

  void _openCreateAnime() {
    Navigator.of(context).push(
      PageRouteBuilder(
        pageBuilder: (_, a, sa) => const AddCustomAnimeScreen(),
        transitionsBuilder: (ctx, a, sa, child) => buildAniPageTransition(
          context: ctx,
          animation: a,
          secondaryAnimation: sa,
          child: child,
          style: AniRouteStyle.slideRightFade,
        ),
      ),
    );
  }

  void _openBulkImport() {
    Navigator.of(context).push(
      PageRouteBuilder(
        pageBuilder: (_, a, sa) => const ImportAnimeScreen(),
        transitionsBuilder: (ctx, a, sa, child) => buildAniPageTransition(
          context: ctx,
          animation: a,
          secondaryAnimation: sa,
          child: child,
          style: AniRouteStyle.slideRightFade,
        ),
      ),
    );
  }

  Future<void> _repairAssets() async {
    final confirmed = await AniDialog.confirm(
      context: context,
      icon: Symbols.auto_fix_high,
      title: 'Repair Missing Artwork',
      message: 'Scan up to 15 incomplete catalog titles and backfill artwork from external sources?',
      confirmLabel: 'Run Repair',
    );
    if (!confirmed || !mounted) return;
    final res = await ref.read(adminActionsProvider.notifier).repairMissingAssets(limit: 15);
    if (!mounted) return;
    if (res != null) {
      AniToast.success(context, 'Repaired ${res['repaired']} / ${res['scanned']} incomplete items');
    } else {
      AniToast.error(
        context,
        ref.read(adminActionsProvider.notifier).lastError ?? 'Artwork repair failed',
      );
    }
  }

  Future<void> _triggerFullSync() async {
    final confirmed = await AniDialog.confirm(
      context: context,
      icon: Symbols.sync,
      title: 'Run Full Sync',
      message: 'Trigger a full catalog sync job in the background?',
      confirmLabel: 'Trigger Sync',
    );
    if (!confirmed || !mounted) return;
    final ok = await ref.read(adminActionsProvider.notifier).triggerSync(job: 'all');
    if (!mounted) return;
    if (ok) {
      AniToast.success(context, 'Full sync dispatched');
    } else {
      AniToast.error(context, ref.read(adminActionsProvider.notifier).lastError ?? 'Sync failed');
    }
  }

  void _toggleThemeMode() {
    final current = ref.read(themeModeProvider);
    final isDark = current == ThemeMode.dark ||
        (current == ThemeMode.system && Theme.of(context).brightness == Brightness.dark);
    ref.read(themeModeProvider.notifier).setThemeMode(isDark ? ThemeMode.light : ThemeMode.dark);
  }

  void _openCommandPalette(UserModel currentUser, List<_AdminSection> visibleSections) {
    final p = AdminPalette.of(context);
    final entries = <AdminCommandEntry>[
      for (final s in visibleSections)
        AdminCommandEntry(
          id: 'nav_${s.name}',
          group: 'Navigation',
          label: s.label,
          icon: s.icon,
          iconColor: s == _activeSection ? p.brand : p.textSecondary,
          onSelect: () => _navigateTo(s),
        ),
      if (currentUser.canManageCatalog) ...[
        AdminCommandEntry(
          id: 'act_create',
          group: 'Quick Actions',
          label: 'Create Custom Anime',
          icon: AdminIconKind.plus,
          iconColor: AdminPalette.orangeBright,
          onSelect: _openCreateAnime,
        ),
        AdminCommandEntry(
          id: 'act_import',
          group: 'Quick Actions',
          label: 'Import Anime by ID',
          icon: AdminIconKind.download,
          iconColor: AdminPalette.sky,
          onSelect: _openBulkImport,
        ),
        AdminCommandEntry(
          id: 'act_repair',
          group: 'Quick Actions',
          label: 'Repair Missing Artwork',
          icon: AdminIconKind.wrench,
          iconColor: AdminPalette.amber,
          onSelect: _repairAssets,
        ),
        AdminCommandEntry(
          id: 'act_sync',
          group: 'Quick Actions',
          label: 'Run Full Catalog Sync',
          icon: AdminIconKind.sync,
          iconColor: AdminPalette.emerald,
          onSelect: _triggerFullSync,
        ),
      ],
      AdminCommandEntry(
        id: 'act_webhook',
        group: 'Quick Actions',
        label: 'Social Webhook Broadcaster',
        icon: AdminIconKind.zap,
        iconColor: AdminPalette.indigo,
        onSelect: () => SocialWebhookBroadcasterDialog.show(context),
      ),
      if (currentUser.normalizedRole == 'admin' || currentUser.normalizedRole == 'super_admin')
        AdminCommandEntry(
          id: 'act_tournaments',
          group: 'Quick Actions',
          label: 'Manage & Create Tournaments',
          icon: AdminIconKind.trophy,
          iconColor: AdminPalette.amber,
          onSelect: () => _navigateTo(_AdminSection.tournaments),
        ),
      AdminCommandEntry(
        id: 'act_theme',
        group: 'Preferences',
        label: 'Toggle Light / Dark Theme',
        icon: p.isDark ? AdminIconKind.sun : AdminIconKind.moon,
        iconColor: AdminPalette.amber,
        onSelect: _toggleThemeMode,
      ),
      AdminCommandEntry(
        id: 'act_refresh',
        group: 'Preferences',
        label: 'Refresh Control Plane Telemetry',
        icon: AdminIconKind.refresh,
        iconColor: p.brand,
        onSelect: () => _refreshAll(currentUser),
      ),
    ];

    AdminCommandPaletteDialog.show(context, entries: entries);
  }

  Widget _buildSectionView(_AdminSection section, UserModel currentUser) {
    return switch (section) {
      _AdminSection.overview => AdminOverviewPanel(
          currentUser: currentUser,
          onCreateAnime: _openCreateAnime,
          onBulkImport: _openBulkImport,
          onRepairAssets: _repairAssets,
          onOpenCatalog: () => _navigateTo(_AdminSection.catalog),
        ),
      _AdminSection.analytics => const AdminAnalyticsPanel(),
      _AdminSection.catalog => AdminCatalogPanel(
          currentUser: currentUser,
          onCreateAnime: _openCreateAnime,
          onBulkImport: _openBulkImport,
          onRepairAssets: _repairAssets,
        ),
      _AdminSection.discover => AdminDiscoverPanel(currentUser: currentUser),
      _AdminSection.curations => AdminCurationsPanel(currentUser: currentUser),
      _AdminSection.tournaments => AdminTournamentsPanel(currentUser: currentUser),
      _AdminSection.posts => AdminPostsPanel(currentUser: currentUser),
      _AdminSection.contentStudio => const CreatorStudioPanel(),
      _AdminSection.users => AdminUsersPanel(currentUser: currentUser),
      _AdminSection.userAnalytics => AdminUserAnalyticsPanel(currentUser: currentUser),
      _AdminSection.reports => const AdminReportsPanel(),
      _AdminSection.sync => AdminSyncPanel(currentUser: currentUser),
      _AdminSection.services => ServiceVerificationPanel(currentUser: currentUser),
      _AdminSection.apiTelemetry => AdminApiTelemetryPanel(
          onOpenSecurity: () => _navigateTo(_AdminSection.securityIncidents),
        ),
      _AdminSection.securityIncidents => const AdminSecurityIncidentsPanel(),
      _AdminSection.audit => const AdminAuditPanel(),
      _AdminSection.settings => AdminSettingsPanel(currentUser: currentUser),
    };
  }

  @override
  Widget build(BuildContext context) {
    final currentUser = ref.watch(currentUserProvider);
    final p = AdminPalette.of(context);

    if (currentUser == null || !currentUser.isAdmin) {
      return Scaffold(
        backgroundColor: p.canvas,
        appBar: AppBar(title: const Text('AniTrack Enterprise Control Plane')),
        body: const ErrorStateWidget(
          title: 'Admin Access Required',
          message: 'Your account does not have administrative permissions for this workspace.',
          icon: Symbols.lock,
        ),
      );
    }

    final width = MediaQuery.sizeOf(context).width;
    final isDesktop = width >= 1024;
    final sections = _visibleSectionsFor(currentUser);
    final activeSection = sections.contains(_activeSection) ? _activeSection : sections.first;
    final selectedIndex = sections.indexOf(activeSection);
    _visitedSections.add(activeSection);

    final mainContent = AniShellBranchTransition(
      activeIndex: selectedIndex,
      child: IndexedStack(
        index: selectedIndex,
        children: [
          for (final section in sections)
            _visitedSections.contains(section)
                ? _buildSectionView(section, currentUser)
                : const SizedBox.shrink(),
        ],
      ),
    );

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyK, control: true): () =>
            _openCommandPalette(currentUser, sections),
        const SingleActivator(LogicalKeyboardKey.keyK, meta: true): () =>
            _openCommandPalette(currentUser, sections),
      },
      child: Focus(
        autofocus: true,
        child: Scaffold(
          key: _scaffoldKey,
          backgroundColor: p.canvas,
          drawer: isDesktop
              ? null
              : Drawer(
                  width: 280,
                  backgroundColor: p.chrome,
                  shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
                  child: SafeArea(
                    child: _AdminSidebarContent(
                      sections: sections,
                      activeSection: activeSection,
                      currentUser: currentUser,
                      collapsed: false,
                      showCloseButton: true,
                      onClose: () => Navigator.of(context).pop(),
                      onSelect: (s) {
                        Navigator.of(context).pop();
                        _navigateTo(s);
                      },
                      onExit: () {
                        Navigator.of(context).pop();
                        Navigator.of(context).maybePop();
                      },
                    ),
                  ),
                ),
          body: SafeArea(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (isDesktop)
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 220),
                    curve: Curves.easeOutCubic,
                    width: _sidebarCollapsed ? 72 : 240,
                    decoration: BoxDecoration(
                      color: p.chrome,
                      border: Border(right: BorderSide(color: p.border)),
                    ),
                    child: _AdminSidebarContent(
                      sections: sections,
                      activeSection: activeSection,
                      currentUser: currentUser,
                      collapsed: _sidebarCollapsed,
                      onToggleCollapse: () => setState(() => _sidebarCollapsed = !_sidebarCollapsed),
                      onSelect: _navigateTo,
                      onExit: () => Navigator.of(context).maybePop(),
                    ),
                  ),
                Expanded(
                  child: Column(
                    children: [
                      _AdminCommandHeader(
                        isDesktop: isDesktop,
                        sidebarCollapsed: _sidebarCollapsed,
                        activeSection: activeSection,
                        onOpenDrawer: () => _scaffoldKey.currentState?.openDrawer(),
                        onToggleSidebar: () => setState(() => _sidebarCollapsed = !_sidebarCollapsed),
                        onOpenPalette: () => _openCommandPalette(currentUser, sections),
                        onToggleTheme: _toggleThemeMode,
                        onOpenBroadcaster: () => SocialWebhookBroadcasterDialog.show(context),
                        onRefresh: () => _refreshAll(currentUser),
                      ),
                      Expanded(
                        child: Align(
                          alignment: Alignment.topCenter,
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 1600),
                            child: mainContent,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _AdminSidebarContent extends StatelessWidget {
  final List<_AdminSection> sections;
  final _AdminSection activeSection;
  final UserModel currentUser;
  final bool collapsed;
  final bool showCloseButton;
  final VoidCallback? onClose;
  final VoidCallback? onToggleCollapse;
  final ValueChanged<_AdminSection> onSelect;
  final VoidCallback onExit;

  const _AdminSidebarContent({
    required this.sections,
    required this.activeSection,
    required this.currentUser,
    required this.collapsed,
    this.showCloseButton = false,
    this.onClose,
    this.onToggleCollapse,
    required this.onSelect,
    required this.onExit,
  });

  @override
  Widget build(BuildContext context) {
    final p = AdminPalette.of(context);
    return Column(
      children: [
        // Brand Header (56px matching web h-14)
        Container(
          height: 56,
          padding: EdgeInsets.symmetric(horizontal: collapsed ? 8 : 14),
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: p.border)),
          ),
          child: collapsed
              ? Center(
                  child: InkWell(
                    onTap: onToggleCollapse,
                    borderRadius: BorderRadius.circular(8),
                    child: const AniBrandMark(iconSize: 28),
                  ),
                )
              : Row(
                  children: [
                    const AniBrandMark(iconSize: 28),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'AniTrack',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              height: 1.1,
                              color: p.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'ENTERPRISE ADMIN',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 9.5,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.7,
                              color: p.brand,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (showCloseButton && onClose != null)
                      _HeaderIconSquare(
                        icon: AdminIconKind.close,
                        tooltip: 'Close Navigation',
                        onTap: onClose!,
                      )
                    else if (onToggleCollapse != null)
                      _HeaderIconSquare(
                        icon: AdminIconKind.chevronLeft,
                        tooltip: 'Collapse Sidebar',
                        onTap: onToggleCollapse!,
                      ),
                  ],
                ),
        ),

        // Scrollable Nav Items
        Expanded(
          child: ListView.separated(
            padding: EdgeInsets.all(collapsed ? 8 : 10),
            itemCount: sections.length,
            separatorBuilder: (_, _) => const SizedBox(height: 3),
            itemBuilder: (_, idx) {
              final s = sections[idx];
              final active = s == activeSection;
              return Tooltip(
                message: collapsed ? s.label : '',
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: () => onSelect(s),
                    borderRadius: BorderRadius.circular(10),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 140),
                      padding: EdgeInsets.symmetric(
                        horizontal: collapsed ? 0 : 11,
                        vertical: 9,
                      ),
                      decoration: BoxDecoration(
                        color: active ? p.brandSoft : Colors.transparent,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: active ? p.brandBorder : Colors.transparent,
                        ),
                      ),
                      child: collapsed
                          ? Center(
                              child: AdminIcon(
                                s.icon,
                                size: 18,
                                color: active ? p.brand : p.textMuted,
                              ),
                            )
                          : Row(
                              children: [
                                AdminIcon(
                                  s.icon,
                                  size: 17,
                                  color: active ? p.brand : p.textMuted,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    s.label,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                                      color: active ? p.brand : p.textSecondary,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),

        // Footer User Profile & Exit
        Container(
          padding: EdgeInsets.all(collapsed ? 8 : 12),
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: p.border)),
          ),
          child: collapsed
              ? Column(
                  children: [
                    Tooltip(
                      message: '${currentUser.username} (${currentUser.role})',
                      child: Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color: p.brandSoft,
                          shape: BoxShape.circle,
                          border: Border.all(color: p.brandBorder),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          currentUser.username.isNotEmpty
                              ? currentUser.username[0].toUpperCase()
                              : 'A',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: p.brand,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    _HeaderIconSquare(
                      icon: AdminIconKind.logOut,
                      tooltip: 'Exit Control Plane',
                      onTap: onExit,
                    ),
                  ],
                )
              : Column(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                      decoration: BoxDecoration(
                        color: p.isDark ? Colors.white.withValues(alpha: 0.03) : const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: p.border),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 30,
                            height: 30,
                            decoration: BoxDecoration(
                              color: p.brandSoft,
                              shape: BoxShape.circle,
                              border: Border.all(color: p.brandBorder),
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              currentUser.username.isNotEmpty
                                  ? currentUser.username[0].toUpperCase()
                                  : 'A',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: p.brand,
                              ),
                            ),
                          ),
                          const SizedBox(width: 9),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  currentUser.username,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: p.textPrimary,
                                  ),
                                ),
                                Text(
                                  currentUser.role.toUpperCase(),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontFamily: 'monospace',
                                    letterSpacing: 0.5,
                                    color: p.brand,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    InkWell(
                      onTap: onExit,
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        height: 32,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: p.border),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            AdminIcon(AdminIconKind.logOut, size: 13, color: p.textMuted),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                'Exit Control Plane',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w500,
                                  color: p.textSecondary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
        ),
      ],
    );
  }
}

class _AdminCommandHeader extends StatelessWidget {
  final bool isDesktop;
  final bool sidebarCollapsed;
  final _AdminSection activeSection;
  final VoidCallback onOpenDrawer;
  final VoidCallback onToggleSidebar;
  final VoidCallback onOpenPalette;
  final VoidCallback onToggleTheme;
  final VoidCallback onOpenBroadcaster;
  final VoidCallback onRefresh;

  const _AdminCommandHeader({
    required this.isDesktop,
    required this.sidebarCollapsed,
    required this.activeSection,
    required this.onOpenDrawer,
    required this.onToggleSidebar,
    required this.onOpenPalette,
    required this.onToggleTheme,
    required this.onOpenBroadcaster,
    required this.onRefresh,
  });

  @override
  Widget build(BuildContext context) {
    final p = AdminPalette.of(context);
    return Container(
      height: 56,
      padding: EdgeInsets.symmetric(horizontal: isDesktop ? 20 : 12),
      decoration: BoxDecoration(
        color: p.chrome.withValues(alpha: 0.94),
        border: Border(bottom: BorderSide(color: p.border)),
      ),
      child: Row(
        children: [
          if (!isDesktop) ...[
            _HeaderIconSquare(
              icon: AdminIconKind.menu,
              tooltip: 'Open Navigation',
              onTap: onOpenDrawer,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                activeSection.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: p.textPrimary,
                ),
              ),
            ),
          ] else ...[
            _HeaderIconSquare(
              icon: sidebarCollapsed ? AdminIconKind.chevronRight : AdminIconKind.chevronLeft,
              tooltip: sidebarCollapsed ? 'Expand Sidebar' : 'Collapse Sidebar',
              onTap: onToggleSidebar,
            ),
            const SizedBox(width: 10),
            Text(
              'Control Plane',
              style: TextStyle(fontSize: 12, color: p.textMuted),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Text('/', style: TextStyle(fontSize: 12, color: p.textMuted)),
            ),
            Expanded(
              child: Text(
                activeSection.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: p.textPrimary,
                ),
              ),
            ),
          ],

          // Quick Command Button
          InkWell(
            onTap: onOpenPalette,
            borderRadius: BorderRadius.circular(10),
            child: Container(
              height: 32,
              padding: EdgeInsets.symmetric(horizontal: isDesktop ? 10 : 8),
              decoration: BoxDecoration(
                color: p.isDark ? Colors.white.withValues(alpha: 0.03) : const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: p.border),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AdminIcon(AdminIconKind.command, size: 14, color: p.textMuted),
                  if (isDesktop) ...[
                    const SizedBox(width: 6),
                    Text(
                      'Quick Command...',
                      style: TextStyle(fontSize: 12, color: p.textMuted),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                      decoration: BoxDecoration(
                        color: p.isDark ? Colors.white.withValues(alpha: 0.08) : const Color(0xFFE2E8F0),
                        borderRadius: BorderRadius.circular(5),
                      ),
                      child: Text(
                        'Ctrl K',
                        style: TextStyle(
                          fontSize: 10,
                          fontFamily: 'monospace',
                          color: p.textMuted,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(width: 6),
          _HeaderIconSquare(
            icon: p.isDark ? AdminIconKind.sun : AdminIconKind.moon,
            iconColor: p.isDark ? AdminPalette.amber : AdminPalette.orange,
            tooltip: 'Toggle Light / Dark Theme',
            onTap: onToggleTheme,
          ),
          const SizedBox(width: 6),
          _HeaderIconSquare(
            icon: AdminIconKind.zap,
            iconColor: AdminPalette.indigo,
            tooltip: 'Social Webhook Broadcaster',
            onTap: onOpenBroadcaster,
          ),
          const SizedBox(width: 6),
          _HeaderIconSquare(
            icon: AdminIconKind.refresh,
            tooltip: 'Refresh Control Plane',
            onTap: onRefresh,
          ),
        ],
      ),
    );
  }
}

class _HeaderIconSquare extends StatelessWidget {
  final AdminIconKind icon;
  final Color? iconColor;
  final String tooltip;
  final VoidCallback onTap;

  const _HeaderIconSquare({
    required this.icon,
    this.iconColor,
    required this.tooltip,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = AdminPalette.of(context);
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: p.border),
          ),
          alignment: Alignment.center,
          child: AdminIcon(icon, size: 15, color: iconColor ?? p.textSecondary),
        ),
      ),
    );
  }
}
