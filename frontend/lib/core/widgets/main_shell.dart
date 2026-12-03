import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/constants/app_breakpoints.dart';
import 'package:anitrack/core/constants/app_constants.dart';
import 'package:anitrack/core/l10n/app_locale.dart';
import 'package:anitrack/core/providers/activity_provider.dart';
import 'package:anitrack/core/providers/data_sync_provider.dart';
import 'package:anitrack/core/providers/feature_flags_provider.dart';
import 'package:anitrack/core/providers/notifications_provider.dart';
import 'package:anitrack/core/router/routes.dart';
import 'package:anitrack/core/theme/ambient_glass_background.dart';
import 'package:anitrack/core/theme/app_transitions.dart';
import 'package:anitrack/core/services/app_background_manager.dart';
import 'package:anitrack/core/theme/theme_provider.dart';
import 'package:anitrack/core/utils/screen_context.dart';
import 'package:anitrack/features/auth/providers/auth_state_provider.dart';
import 'package:anitrack/features/search/providers/search_provider.dart';
import 'package:anitrack/shared/design_system/ani_brand_mark.dart';
import 'package:anitrack/shared/design_system/ani_nav_card.dart';
import 'package:anitrack/shared/design_system/in_app_notification.dart';
import 'package:anitrack/shared/widgets/activity_center_sheet.dart';
import 'package:anitrack/shared/widgets/anime_reminder_bell.dart';
import 'package:anitrack/shared/widgets/glass_container.dart';
import 'package:anitrack/shared/widgets/launch_ad_dialog.dart';
import 'package:anitrack/shared/widgets/notifications_inbox_sheet.dart';

typedef _NavDestination = ({
  int branchIndex,
  String title,
  IconData icon,
  String tooltip,
});

class MainShellBranchScope extends StatelessWidget {
  final StatefulNavigationShell navigationShell;

  const MainShellBranchScope({
    super.key,
    required this.navigationShell,
  });

  @override
  Widget build(BuildContext context) {
    return AniShellBranchTransition(
      activeIndex: navigationShell.currentIndex,
      child: navigationShell,
    );
  }
}

class MainShell extends ConsumerStatefulWidget {
  final Widget shellChild;
  final String currentPath;
  final GlobalKey<NavigatorState> shellNavigatorKey;

  const MainShell({
    super.key,
    required this.shellChild,
    required this.currentPath,
    required this.shellNavigatorKey,
  });

  @override
  ConsumerState<MainShell> createState() => _MainShellState();
}

class _MainShellState extends ConsumerState<MainShell> {
  bool _isCollapsed = false;
  int _lastBranchIndex = 0;
  DateTime? _lastBackPressAt;
  bool _showScrollToTop = false;
  ScrollPosition? _activeScrollPosition;

  @override
  void initState() {
    super.initState();
    _syncLastBranchFromPath(widget.currentPath);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      LaunchAdDialog.checkAndShow(context, ref);
    });
  }

  @override
  void didUpdateWidget(covariant MainShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.currentPath != widget.currentPath) {
      _syncLastBranchFromPath(widget.currentPath);
      if (_showScrollToTop) {
        _showScrollToTop = false;
      }
      _activeScrollPosition = null;
    }
  }

  int? _branchIndexForPath(String path) {
    if (path == AppRoutes.discover) return 0;
    if (path == AppRoutes.feed) return 1;
    if (path == AppRoutes.social) return 2;
    if (path == AppRoutes.search) return 3;
    if (path == AppRoutes.watchlist) return 4;
    if (path == AppRoutes.profile) return 5;
    if (path == AppRoutes.adminDashboard) return 6;
    return null;
  }

  String _routeForBranchIndex(int index) {
    return switch (index) {
      0 => AppRoutes.discover,
      1 => AppRoutes.feed,
      2 => AppRoutes.social,
      3 => AppRoutes.search,
      4 => AppRoutes.watchlist,
      5 => AppRoutes.profile,
      6 => AppRoutes.adminDashboard,
      _ => AppRoutes.discover,
    };
  }

  void _syncLastBranchFromPath(String path) {
    final idx = _branchIndexForPath(path);
    if (idx != null && idx != 6) {
      _lastBranchIndex = idx;
    } else if (path.startsWith('/settings')) {
      _lastBranchIndex = 5;
    }
  }

  void _onTap(int index) {
    if (_showScrollToTop) {
      setState(() => _showScrollToTop = false);
    }
    _activeScrollPosition = null;
    if (index != 6) {
      _lastBranchIndex = index;
    }
    context.go(_routeForBranchIndex(index));
    ref.read(dataSyncProvider.notifier).checkAndSync(
          reason: 'navigation_tab_switch',
          minInterval: const Duration(seconds: 30),
        );
  }

  void _handlePopInvoked(bool didPop, Object? result) {
    if (didPop) return;
    final shellNav = widget.shellNavigatorKey.currentState;
    if (shellNav != null && shellNav.canPop()) {
      shellNav.pop();
      return;
    }
    if (_lastBranchIndex != 0) {
      _onTap(0);
      return;
    }
    final now = DateTime.now();
    if (_lastBackPressAt == null ||
        now.difference(_lastBackPressAt!) > const Duration(seconds: 2)) {
      _lastBackPressAt = now;
      InAppNotification.info(
        context,
        context.l10n.pressBackAgainToExit,
        duration: const Duration(seconds: 2),
      );
      return;
    }
    AppBackgroundManager.moveToBackground();
  }

  bool _handleScrollNotification(ScrollNotification notification) {
    if (notification.metrics.axis != Axis.vertical || notification.depth != 0) {
      return false;
    }
    final ctx = notification.context;
    if (ctx != null) {
      _activeScrollPosition = Scrollable.maybeOf(ctx)?.position;
    }
    final shouldShow = notification.metrics.pixels > 420;
    if (shouldShow != _showScrollToTop) {
      setState(() => _showScrollToTop = shouldShow);
    }
    return false;
  }

  Future<void> _scrollToTop() async {
    final pos = _activeScrollPosition;
    if (pos != null && pos.hasPixels) {
      await pos.animateTo(
        0,
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeOutCubic,
      );
      if (mounted) {
        setState(() => _showScrollToTop = false);
      }
    }
  }

  Widget _buildShellContent(BuildContext context) {
    final screen = ScreenContext.of(context);
    final showFab = _showScrollToTop && !screen.isKeyboardVisible;
    final cs = Theme.of(context).colorScheme;

    return NotificationListener<ScrollNotification>(
      onNotification: _handleScrollNotification,
      child: Stack(
        children: [
          widget.shellChild,
          Positioned(
            top: 10 + screen.topBarInset,
            right: 14 + screen.rightCutoutInset,
            child: const _ActivityStatusPill(),
          ),
          Positioned(
            right: 16 + screen.rightCutoutInset,
            bottom: 16 + (screen.isMobile ? 0 : screen.bottomBarInset),
            child: IgnorePointer(
              ignoring: !showFab,
              child: AnimatedScale(
                scale: showFab ? 1.0 : 0.0,
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOutBack,
                child: AnimatedOpacity(
                  opacity: showFab ? 1.0 : 0.0,
                  duration: const Duration(milliseconds: 160),
                  child: Tooltip(
                    message: context.l10n.backToTop,
                    child: FloatingActionButton.small(
                      heroTag: 'anitrack_scroll_to_top',
                      elevation: 3,
                      backgroundColor: cs.primaryContainer,
                      foregroundColor: cs.onPrimaryContainer,
                      onPressed: _scrollToTop,
                      child: const Icon(Symbols.arrow_upward, size: 18),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  List<_NavDestination> _getDestinations(
    BuildContext context,
    FeatureFlagsState flags, {
    bool includeAdmin = false,
  }) {
    final l10n = context.l10n;
    return [
      (
        branchIndex: 0,
        title: l10n.navDiscover,
        icon: Symbols.explore,
        tooltip: l10n.navDiscoverTooltip,
      ),
      if (flags.isFeedEnabled)
        (
          branchIndex: 1,
          title: l10n.navFeed,
          icon: Symbols.newspaper,
          tooltip: l10n.navFeedTooltip,
        ),
      if (flags.isSocialEnabled)
        (
          branchIndex: 2,
          title: l10n.navSocial,
          icon: Symbols.forum,
          tooltip: l10n.navSocialTooltip,
        ),
      (
        branchIndex: 3,
        title: l10n.navSearch,
        icon: Symbols.travel_explore,
        tooltip: l10n.navSearchTooltip,
      ),
      (
        branchIndex: 4,
        title: l10n.navMyList,
        icon: Symbols.video_library,
        tooltip: l10n.navMyListTooltip,
      ),
      (
        branchIndex: 5,
        title: l10n.navSettings,
        icon: Symbols.settings,
        tooltip: l10n.navSettingsTooltip,
      ),
      if (includeAdmin)
        (
          branchIndex: 6,
          title: l10n.systemAdminDashboard,
          icon: Symbols.admin_panel_settings,
          tooltip: l10n.systemAdminDashboardSub,
        ),
    ];
  }

  void _focusSearchFromShortcut() {
    _onTap(3);
    ref.read(searchFocusRequestProvider.notifier).state++;
  }

  void _switchVisibleTabShortcut(List<_NavDestination> destinations, int slot) {
    if (slot >= 0 && slot < destinations.length) {
      _onTap(destinations[slot].branchIndex);
    }
  }

  bool _isEditableFocused() {
    final focusCtx = FocusManager.instance.primaryFocus?.context;
    if (focusCtx == null) return false;
    return focusCtx.widget is EditableText ||
        focusCtx.findAncestorWidgetOfExactType<EditableText>() != null;
  }

  @override
  Widget build(BuildContext context) {
    final flags = ref.watch(featureFlagsProvider);
    final isAdmin = ref.watch(
      currentUserProvider.select((u) => u?.isAdmin == true),
    );
    final destinations = _getDestinations(
      context,
      flags,
      includeAdmin: isAdmin,
    );
    final mobileDestinations = _getDestinations(context, flags);
    final rootBranch = _branchIndexForPath(widget.currentPath);
    final isRootTabRoute = rootBranch != null;
    final currentBranch = rootBranch ??
        (widget.currentPath.startsWith('/settings') ? 5 : _lastBranchIndex);
    final selectedVisibleIndex =
        destinations.indexWhere((d) => d.branchIndex == currentBranch);
    final mobileSelectedVisibleIndex =
        mobileDestinations.indexWhere((d) => d.branchIndex == currentBranch);

    if (selectedVisibleIndex < 0 && (currentBranch == 1 || currentBranch == 2)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          context.go(AppRoutes.discover);
        }
      });
    }

    final safeSelectedIndex = selectedVisibleIndex >= 0 ? selectedVisibleIndex : 0;
    final safeMobileSelectedIndex =
        mobileSelectedVisibleIndex >= 0 ? mobileSelectedVisibleIndex : 0;
    final viewportWidth = MediaQuery.sizeOf(context).width;
    final discoverAccentUrl =
        currentBranch == 0 && isRootTabRoute ? ref.watch(ambientDiscoverImageUrlProvider) : null;
    final watchlistAccent =
        currentBranch == 4 && isRootTabRoute ? ref.watch(ambientWatchlistTintProvider) : null;

    final Widget shellBody;
    if (viewportWidth >= AppBreakpoints.compactDesktop) {
      shellBody = _buildDesktopLayout(
        context,
        destinations,
        safeSelectedIndex,
        isNarrowDesktop: viewportWidth < AppBreakpoints.desktop,
      );
    } else if (viewportWidth >= AppBreakpoints.mobile) {
      shellBody = _buildTabletLayout(context, destinations, safeSelectedIndex);
    } else {
      shellBody = _buildMobileLayout(
        context,
        mobileDestinations,
        safeMobileSelectedIndex,
        showBottomNav: isRootTabRoute && widget.currentPath != AppRoutes.adminDashboard,
      );
    }

    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.keyK, control: true):
            _focusSearchFromShortcut,
        const SingleActivator(LogicalKeyboardKey.keyK, meta: true):
            _focusSearchFromShortcut,
        const SingleActivator(LogicalKeyboardKey.slash): () {
          if (!_isEditableFocused()) {
            _focusSearchFromShortcut();
          }
        },
        const SingleActivator(LogicalKeyboardKey.escape): () {
          if (_isEditableFocused()) {
            FocusManager.instance.primaryFocus?.unfocus();
          }
        },
        const SingleActivator(LogicalKeyboardKey.digit1, control: true): () =>
            _switchVisibleTabShortcut(destinations, 0),
        const SingleActivator(LogicalKeyboardKey.digit2, control: true): () =>
            _switchVisibleTabShortcut(destinations, 1),
        const SingleActivator(LogicalKeyboardKey.digit3, control: true): () =>
            _switchVisibleTabShortcut(destinations, 2),
        const SingleActivator(LogicalKeyboardKey.digit4, control: true): () =>
            _switchVisibleTabShortcut(destinations, 3),
      },
      child: PopScope(
        canPop: false,
        onPopInvokedWithResult: _handlePopInvoked,
        child: AmbientGlassSurface(
          accentImageUrl: discoverAccentUrl,
          primaryAccent: watchlistAccent,
          child: shellBody,
        ),
      ),
    );
  }

  Widget _buildDesktopLayout(
    BuildContext context,
    List<_NavDestination> destinations,
    int selectedIndex, {
    bool isNarrowDesktop = false,
  }) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final themeMode = ref.watch(themeModeProvider);

    final isAutoCollapsed = _isCollapsed || isNarrowDesktop;
    final sidebarWidth = isAutoCollapsed ? 72.0 : 218.0;
    final isDark = theme.brightness == Brightness.dark;
    final glassEnabled = AppSurfaces.isGlassEnabled(context);

    return Scaffold(
      body: Row(
        children: [
          RepaintBoundary(
            child: ClipRect(
              child: BackdropFilter(
                enabled: glassEnabled,
                filter: ImageFilter.blur(
                  sigmaX: AppSurfaces.overlayBlurSigma,
                  sigmaY: AppSurfaces.overlayBlurSigma,
                ),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeInOutCubic,
                  width: sidebarWidth,
                  decoration: BoxDecoration(
                    color: isDark
                        ? colorScheme.surfaceContainerLowest.withValues(
                            alpha: glassEnabled ? 0.72 : 1.0,
                          )
                        : colorScheme.surfaceContainerLow.withValues(
                            alpha: glassEnabled ? 0.88 : 1.0,
                          ),
                    border: Border(
                      right: BorderSide(
                        color: colorScheme.outlineVariant.withValues(
                          alpha: isDark ? 0.22 : 0.28,
                        ),
                        width: 1,
                      ),
                    ),
                  ),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final effectiveCollapsed =
                          _isCollapsed || isNarrowDesktop || constraints.maxWidth < 185;
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // Header / Branding
                          Padding(
                            padding: EdgeInsets.fromLTRB(
                              effectiveCollapsed ? 10 : 14,
                              16,
                              effectiveCollapsed ? 10 : 10,
                              14,
                            ),
                            child: Row(
                              mainAxisAlignment: effectiveCollapsed
                                  ? MainAxisAlignment.center
                                  : MainAxisAlignment.spaceBetween,
                              children: [
                                Flexible(
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const AniBrandMark(iconSize: 42, padding: 0),
                                      if (!effectiveCollapsed) ...[
                                        const SizedBox(width: 9),
                                        Flexible(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Text(
                                                AppConstants.appName,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: theme.textTheme.titleMedium?.copyWith(
                                                  fontWeight: FontWeight.w800,
                                                  letterSpacing: -0.3,
                                                ),
                                              ),
                                              Text(
                                                context.l10n.navAppSubtitle,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  fontSize: 8.5,
                                                  fontWeight: FontWeight.w700,
                                                  letterSpacing: 1.0,
                                                  color: colorScheme.primary,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                                if (!effectiveCollapsed)
                                  IconButton(
                                    iconSize: 18,
                                    padding: EdgeInsets.zero,
                                    constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                                    icon: Icon(
                                      Symbols.menu_open,
                                      color: colorScheme.onSurfaceVariant,
                                    ),
                                    tooltip: context.l10n.collapseSidebar,
                                    onPressed: () => setState(() => _isCollapsed = true),
                                  ),
                              ],
                            ),
                          ),

                          Divider(
                            height: 1,
                            thickness: 1,
                            color: colorScheme.outlineVariant.withValues(alpha: 0.16),
                          ),

                          // Navigation Items
                          Expanded(
                            child: ListView.separated(
                              padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                              itemCount: destinations.length,
                              separatorBuilder: (_, _) => const SizedBox(height: 8),
                              itemBuilder: (context, index) {
                                final item = destinations[index];
                                final isSelected = index == selectedIndex;

                                return _buildSidebarButton(
                                  context,
                                  title: item.title,
                                  icon: item.icon,
                                  tooltip: item.tooltip,
                                  isSelected: isSelected,
                                  isCollapsed: effectiveCollapsed,
                                  onTap: () => _onTap(item.branchIndex),
                                );
                              },
                            ),
                          ),

                          // Footer Utilities (Notifications, Theme Toggle & Collapse Control)
                          Divider(
                            height: 1,
                            thickness: 1,
                            color: colorScheme.outlineVariant.withValues(alpha: 0.16),
                          ),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                            child: Column(
                              children: [
                                _buildSidebarNotificationButton(
                                  context,
                                  isCollapsed: effectiveCollapsed,
                                ),
                                _buildSidebarUtilityButton(
                                  context,
                                  icon: themeMode == ThemeMode.light
                                      ? Symbols.light_mode
                                      : Symbols.dark_mode,
                                  title: themeMode == ThemeMode.light
                                      ? context.l10n.lightTheme
                                      : context.l10n.darkTheme,
                                  tooltip: context.l10n.switchAppearance,
                                  isCollapsed: effectiveCollapsed,
                                  onTap: () {
                                    final next = themeMode == ThemeMode.light
                                        ? ThemeMode.dark
                                        : ThemeMode.light;
                                    ref.read(themeModeProvider.notifier).setThemeMode(next);
                                  },
                                ),

                                if (effectiveCollapsed && _isCollapsed && !isNarrowDesktop) ...[
                                  const SizedBox(height: 8),
                                  AniNavCard(
                                    icon: Symbols.chevron_right,
                                    title: context.l10n.expandSidebar,
                                    tooltip: context.l10n.expandSidebar,
                                    isCollapsed: true,
                                    height: 38,
                                    iconSize: 18,
                                    onTap: () => setState(() => _isCollapsed = false),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            child: RepaintBoundary(
              child: _buildShellContent(context),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSidebarButton(
    BuildContext context, {
    required String title,
    required IconData icon,
    required String tooltip,
    required bool isSelected,
    required bool isCollapsed,
    required VoidCallback onTap,
  }) {
    return AniNavCard(
      icon: icon,
      title: title,
      tooltip: tooltip,
      isSelected: isSelected,
      isCollapsed: isCollapsed,
      height: 42,
      iconSize: 19,
      fontSize: 13,
      onTap: onTap,
    );
  }

  Widget _buildSidebarNotificationButton(
    BuildContext context, {
    required bool isCollapsed,
  }) {
    final enabled = ref.watch(
      featureFlagsProvider.select((f) => f.isNotificationsEnabled),
    );
    if (!enabled) return const SizedBox.shrink();
    final unread = ref.watch(
      notificationsProvider.select((s) => s.unreadCount),
    );
    final label = unread > 0 ? 'Notifications ($unread)' : 'Notifications';
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: _buildSidebarUtilityButton(
        context,
        icon: unread > 0 ? Symbols.notifications_active : Symbols.notifications,
        title: label,
        tooltip: label,
        isCollapsed: isCollapsed,
        badgeCount: unread,
        onTap: () => NotificationsInboxSheet.show(context),
      ),
    );
  }

  Widget _buildSidebarUtilityButton(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String tooltip,
    required bool isCollapsed,
    int badgeCount = 0,
    required VoidCallback onTap,
  }) {
    return AniNavCard(
      icon: icon,
      title: title,
      tooltip: tooltip,
      isCollapsed: isCollapsed,
      height: 38,
      iconSize: 18,
      fontSize: 12.5,
      badgeCount: badgeCount,
      onTap: onTap,
    );
  }

  Widget _buildTabletLayout(
    BuildContext context,
    List<_NavDestination> destinations,
    int selectedIndex,
  ) {
    final themeMode = ref.watch(themeModeProvider);
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final screen = ScreenContext.of(context);

    return Scaffold(
      body: Row(
        children: [
          SafeArea(
            right: false,
            child: NavigationRail(
              selectedIndex: selectedIndex,
              onDestinationSelected: (visibleIdx) => _onTap(destinations[visibleIdx].branchIndex),
              labelType: screen.isShortViewport
                  ? NavigationRailLabelType.none
                  : NavigationRailLabelType.selected,
              trailing: Expanded(
                child: Align(
                  alignment: Alignment.bottomCenter,
                  child: Padding(
                    padding: EdgeInsets.only(bottom: screen.isShortViewport ? 4 : 12),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const NotificationInboxBellButton(size: 20),
                        const SizedBox(height: 4),
                        Tooltip(
                          message: 'Switch appearance',
                          child: IconButton(
                            icon: Icon(
                              themeMode == ThemeMode.light
                                  ? Symbols.light_mode
                                  : Symbols.dark_mode,
                              size: 20,
                              color: colorScheme.onSurfaceVariant,
                            ),
                            onPressed: () {
                              final next = themeMode == ThemeMode.light
                                  ? ThemeMode.dark
                                  : ThemeMode.light;
                              ref.read(themeModeProvider.notifier).setThemeMode(next);
                            },
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              leading: Padding(
                padding: EdgeInsets.symmetric(vertical: screen.isShortViewport ? 4 : 12),
                child: const AniBrandMark(iconSize: 38, padding: 0),
              ),
              destinations: destinations
                  .map(
                    (d) => NavigationRailDestination(
                      icon: Icon(d.icon),
                      selectedIcon: Icon(d.icon, fill: 1),
                      label: Text(d.title),
                    ),
                  )
                  .toList(),
            ),
          ),
          const VerticalDivider(thickness: 1, width: 1),
          Expanded(
            child: RepaintBoundary(
              child: _buildShellContent(context),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMobileLayout(
    BuildContext context,
    List<_NavDestination> destinations,
    int selectedIndex, {
    bool showBottomNav = true,
  }) {
    final theme = Theme.of(context);
    final screen = ScreenContext.of(context);
    final navHeight = screen.isShortViewport ? 52.0 : 58.0;

    return Scaffold(
      body: _buildShellContent(context),
      bottomNavigationBar: (!showBottomNav || screen.isKeyboardVisible)
          ? null
          : ClipRect(
              child: BackdropFilter(
                enabled: AppSurfaces.isGlassEnabled(context),
                filter: ImageFilter.blur(
                  sigmaX: AppSurfaces.overlayBlurSigma,
                  sigmaY: AppSurfaces.overlayBlurSigma,
                ),
                child: NavigationBarTheme(
                  data: theme.navigationBarTheme.copyWith(height: navHeight),
                  child: NavigationBar(
                    height: navHeight,
                    labelBehavior: screen.isCompactMobile
                        ? NavigationDestinationLabelBehavior.onlyShowSelected
                        : NavigationDestinationLabelBehavior.alwaysShow,
                    backgroundColor: AppSurfaces.cardFill(
                      context,
                      tier: GlassSurfaceTier.overlay,
                    ),
                    elevation: 0,
                    selectedIndex: selectedIndex,
                    onDestinationSelected: (visibleIdx) => _onTap(destinations[visibleIdx].branchIndex),
                    destinations: destinations
                        .map(
                          (d) => NavigationDestination(
                            icon: Icon(d.icon),
                            selectedIcon: Icon(d.icon, fill: 1),
                            label: d.title,
                          ),
                        )
                        .toList(),
                  ),
                ),
              ),
            ),
    );
  }
}

class _ActivityStatusPill extends ConsumerWidget {
  const _ActivityStatusPill();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hasActive = ref.watch(hasActiveTasksProvider);
    final latestTask = ref.watch(latestActiveTaskProvider);
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    return AnimatedOpacity(
      opacity: hasActive ? 1.0 : 0.0,
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeInOut,
      child: IgnorePointer(
        ignoring: !hasActive,
        child: AnimatedScale(
          scale: hasActive ? 1.0 : 0.85,
          duration: const Duration(milliseconds: 240),
          curve: Curves.easeOutBack,
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: () => ActivityCenterSheet.show(context),
              borderRadius: BorderRadius.circular(20),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6.5),
                decoration: BoxDecoration(
                  color: isDark
                      ? colorScheme.surfaceContainerHigh.withValues(alpha: 0.92)
                      : colorScheme.surface.withValues(alpha: 0.94),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: colorScheme.primary.withValues(alpha: 0.38),
                    width: 1,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: colorScheme.primary.withValues(alpha: 0.22),
                      blurRadius: 10,
                      spreadRadius: 0.5,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: 12,
                      height: 12,
                      child: TickerMode(
                        enabled: hasActive,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: colorScheme.primary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      latestTask?.title ?? context.l10n.backgroundActivity,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: colorScheme.onSurface,
                        letterSpacing: -0.1,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
