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
import 'package:anitrack/core/providers/shell_top_bar_provider.dart';
import 'package:anitrack/core/router/routes.dart';
import 'package:anitrack/core/theme/ambient_glass_background.dart';
import 'package:anitrack/core/theme/app_theme.dart';
import 'package:anitrack/core/theme/app_transitions.dart';
import 'package:anitrack/core/services/app_background_manager.dart';
import 'package:anitrack/core/theme/theme_provider.dart';
import 'package:anitrack/core/utils/platform_guard.dart';
import 'package:anitrack/core/utils/screen_context.dart';
import 'package:anitrack/core/widgets/ani_shell_top_bar.dart';
import 'package:anitrack/core/widgets/desktop_sidebar_profile_card.dart';
import 'package:anitrack/features/auth/providers/auth_state_provider.dart';
import 'package:anitrack/features/search/widgets/anime_search_command_palette.dart';
import 'package:anitrack/shared/design_system/ani_brand_mark.dart';
import 'package:anitrack/shared/design_system/ani_nav_card.dart';
import 'package:anitrack/shared/widgets/activity_center_sheet.dart';
import 'package:anitrack/shared/widgets/app_exit_confirmation_dialog.dart';
import 'package:anitrack/shared/widgets/glass_container.dart';
import 'package:anitrack/shared/widgets/goblin_icons.dart';
import 'package:anitrack/shared/widgets/launch_ad_dialog.dart';

typedef _NavDestination = ({
  int branchIndex,
  String title,
  IconData icon,
  Widget Function(BuildContext context, Color color, bool selected, double size)? iconBuilder,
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
  final GlobalKey _shellChildHostKey = GlobalKey(debugLabel: 'mainShellChildHost');
  bool _isCollapsed = false;
  int _lastBranchIndex = 0;
  double _lastNonZeroWidth = 1280.0;
  bool _exitDialogVisible = false;
  final ValueNotifier<bool> _showScrollToTop = ValueNotifier<bool>(false);
  BuildContext? _activeScrollContext;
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
      if (_showScrollToTop.value) {
        _showScrollToTop.value = false;
      }
      _activeScrollContext = null;
      _activeScrollPosition = null;
    }
  }

  @override
  void dispose() {
    _showScrollToTop.dispose();
    super.dispose();
  }

  int? _branchIndexForPath(String path) {
    if (path == AppRoutes.discover) return 0;
    if (path == AppRoutes.community ||
        path == AppRoutes.feed ||
        path == AppRoutes.social) {
      return 1;
    }
    if (path == AppRoutes.search) return 2;
    if (path == AppRoutes.watchlist) return 3;
    if (path == AppRoutes.goblinList) return 4;
    if (path == AppRoutes.goblinConspiracy) return 5;
    if (path == AppRoutes.profile) return 99;
    return null;
  }

  bool _isRootTopBarPath(String path) {
    return path == AppRoutes.discover ||
        path == AppRoutes.community ||
        path == AppRoutes.feed ||
        path == AppRoutes.social ||
        path == AppRoutes.search ||
        path == AppRoutes.watchlist ||
        path == AppRoutes.goblinList ||
        path == AppRoutes.goblinConspiracy ||
        path == AppRoutes.profile;
  }

  String _routeForBranchIndex(int index) {
    return switch (index) {
      0 => AppRoutes.discover,
      1 => AppRoutes.community,
      2 => AppRoutes.search,
      3 => AppRoutes.watchlist,
      4 => AppRoutes.goblinList,
      5 => AppRoutes.goblinConspiracy,
      99 => AppRoutes.profile,
      _ => AppRoutes.discover,
    };
  }

  void _syncLastBranchFromPath(String path) {
    final isSettingsPath =
        path == AppRoutes.profile || path.startsWith('/settings');
    if (!isSettingsPath && path.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        ref.read(lastNonSettingsRouteProvider.notifier).state = path;
      });
    }
    final idx = _branchIndexForPath(path);
    if (idx != null && idx != 99) {
      _lastBranchIndex = idx;
    }
  }

  void _onTap(int index) {
    if (_showScrollToTop.value) {
      _showScrollToTop.value = false;
    }
    _activeScrollContext = null;
    _activeScrollPosition = null;
    if (index != 99) {
      _lastBranchIndex = index;
    }
    context.go(_routeForBranchIndex(index));
    final isGoblinBranch = index == 4 || index == 5;
    ref.read(dataSyncProvider.notifier).checkAndSync(
          reason: isGoblinBranch ? 'goblin_branch_focus' : 'navigation_tab_switch',
          minInterval: Duration(seconds: isGoblinBranch ? 2 : 30),
        );
  }

  void _handlePopInvoked(bool didPop, Object? result) {
    if (didPop) return;
    final shellNav = widget.shellNavigatorKey.currentState;
    if (shellNav != null && shellNav.canPop()) {
      shellNav.pop();
      return;
    }
    final isSettingsPath = widget.currentPath == AppRoutes.profile ||
        widget.currentPath.startsWith('/settings');
    if (isSettingsPath) {
      navigateBackFromSettings(context, ref);
      return;
    }
    if (_lastBranchIndex != 0) {
      _onTap(0);
      return;
    }
    if (_exitDialogVisible) return;
    _exitDialogVisible = true;
    showAppExitConfirmationDialog(
      context,
      showMinimizeOption: true,
    ).then((choice) {
      _exitDialogVisible = false;
      if (!mounted) return;
      if (choice == AppExitChoice.background) {
        AppBackgroundManager.moveToBackground();
      } else if (choice == AppExitChoice.exit) {
        AppBackgroundManager.exitApp();
      }
    });
  }

  bool _handleScrollNotification(ScrollNotification notification) {
    if (notification.metrics.axis != Axis.vertical || notification.depth != 0) {
      return false;
    }
    final ctx = notification.context;
    if (ctx != null && !identical(ctx, _activeScrollContext)) {
      _activeScrollContext = ctx;
      _activeScrollPosition = Scrollable.maybeOf(ctx)?.position;
    }
    final shouldShow = notification.metrics.pixels > 420;
    if (shouldShow != _showScrollToTop.value) {
      _showScrollToTop.value = shouldShow;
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
        _showScrollToTop.value = false;
      }
    }
  }

  Widget _buildShellContent(BuildContext context) {
    final screen = ScreenContext.viewportOf(context);
    final cs = Theme.of(context).colorScheme;
    final showTopBar = _isRootTopBarPath(widget.currentPath);
    final topClearance =
        showTopBar ? AniShellTopBar.totalClearanceFor(context) : 0.0;

    return NotificationListener<ScrollNotification>(
      onNotification: _handleScrollNotification,
      child: Stack(
        children: [
          Positioned.fill(
            child: AniShellTopBarScope(
              topClearance: topClearance,
              child: KeyedSubtree(
                key: _shellChildHostKey,
                child: widget.shellChild,
              ),
            ),
          ),
          if (showTopBar)
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: AniShellTopBar(currentPath: widget.currentPath),
            ),
          Positioned(
            top: showTopBar ? topClearance + 8 : 10 + screen.topBarInset,
            right: 14 + screen.rightCutoutInset,
            child: const _ActivityStatusPill(),
          ),
          Positioned(
            right: 16 + screen.rightCutoutInset,
            bottom: (widget.currentPath.startsWith(AppRoutes.community) ||
                        widget.currentPath.startsWith(AppRoutes.feed) ||
                        widget.currentPath.startsWith(AppRoutes.social)
                    ? 84
                    : 16) +
                (screen.isMobile ? 0 : screen.bottomBarInset),
            child: ValueListenableBuilder<bool>(
              valueListenable: _showScrollToTop,
              builder: (context, isScrolledPast, _) {
                final showFab =
                    isScrolledPast && !ScreenContext.isKeyboardVisibleOf(context);
                return IgnorePointer(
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
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  List<_NavDestination> _getDestinations(
    BuildContext context, {
    required bool isFeedEnabled,
    required bool isSocialEnabled,
    required bool isGoblinListEnabled,
    required bool isGoblinConspiracyEnabled,
    bool compactLabels = false,
  }) {
    final l10n = context.l10n;
    final communityEnabled = isFeedEnabled || isSocialEnabled;
    final communityLabel = isFeedEnabled && isSocialEnabled
        ? 'Community'
        : (isFeedEnabled ? l10n.navFeed : l10n.navSocial);

    return [
      (
        branchIndex: 0,
        title: l10n.navDiscover,
        icon: Symbols.explore,
        iconBuilder: null,
        tooltip: l10n.navDiscoverTooltip,
      ),
      if (communityEnabled)
        (
          branchIndex: 1,
          title: communityLabel,
          icon: Symbols.forum,
          iconBuilder: null,
          tooltip: 'Feed & Social Community',
        ),
      (
        branchIndex: 2,
        title: l10n.navSearch,
        icon: Symbols.travel_explore,
        iconBuilder: null,
        tooltip: l10n.navSearchTooltip,
      ),
      (
        branchIndex: 3,
        title: l10n.navMyList,
        icon: Symbols.video_library,
        iconBuilder: null,
        tooltip: l10n.navMyListTooltip,
      ),
      if (isGoblinListEnabled)
        (
          branchIndex: 4,
          title: compactLabels ? 'Goblin' : 'Goblin List',
          icon: Symbols.bookmarks,
          iconBuilder: (_, color, selected, size) =>
              GoblinCrestIcon(size: size, color: color, filled: selected),
          tooltip: 'Goblin List Weekly Recommendations',
        ),
      if (isGoblinConspiracyEnabled)
        (
          branchIndex: 5,
          title: compactLabels ? 'Board' : 'Conspiracy',
          icon: Symbols.hub,
          iconBuilder: (_, color, selected, size) =>
              GoblinConspiracyIcon(size: size, color: color, filled: selected),
          tooltip: 'Goblin Conspiracy Game & Memos',
        ),
    ];
  }

  void _focusSearchFromShortcut() {
    AnimeSearchCommandPalette.show(context);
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
    final isFeedEnabled = ref.watch(
      featureFlagsProvider.select((f) => f.isFeedEnabled),
    );
    final isSocialEnabled = ref.watch(
      featureFlagsProvider.select((f) => f.isSocialEnabled),
    );
    final isGoblinListEnabled = ref.watch(
      featureFlagsProvider.select((f) => f.isGoblinListEnabled),
    );
    final isGoblinConspiracyEnabled = ref.watch(
      featureFlagsProvider.select((f) => f.isGoblinConspiracyEnabled),
    );
    final isScheduleEnabled = ref.watch(
      featureFlagsProvider.select((f) => f.isPageEnabled('schedule')),
    );
    final isUpcomingEnabled = ref.watch(
      featureFlagsProvider.select((f) => f.isPageEnabled('upcoming')),
    );
    final isNewEpisodesEnabled = ref.watch(
      featureFlagsProvider.select((f) => f.isNewEpisodesRailEnabled),
    );
    final destinations = _getDestinations(
      context,
      isFeedEnabled: isFeedEnabled,
      isSocialEnabled: isSocialEnabled,
      isGoblinListEnabled: isGoblinListEnabled,
      isGoblinConspiracyEnabled: isGoblinConspiracyEnabled,
    );
    final mobileDestinations = _getDestinations(
      context,
      isFeedEnabled: isFeedEnabled,
      isSocialEnabled: isSocialEnabled,
      isGoblinListEnabled: isGoblinListEnabled,
      isGoblinConspiracyEnabled: isGoblinConspiracyEnabled,
      compactLabels: true,
    );
    final rootBranch = _branchIndexForPath(widget.currentPath);
    final isRootTabRoute = rootBranch != null;
    final currentBranch = rootBranch ??
        (widget.currentPath.startsWith('/settings') ? 99 : _lastBranchIndex);
    final selectedVisibleIndex =
        destinations.indexWhere((d) => d.branchIndex == currentBranch);
    final mobileSelectedVisibleIndex =
        mobileDestinations.indexWhere((d) => d.branchIndex == currentBranch);

    if (selectedVisibleIndex < 0 &&
        (currentBranch == 1 || currentBranch == 4 || currentBranch == 5)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          context.go(AppRoutes.discover);
        }
      });
    }

    final isShortcutRouteActive =
        widget.currentPath == AppRoutes.schedule ||
        widget.currentPath == AppRoutes.newEpisodes ||
        widget.currentPath.startsWith(AppRoutes.upcoming);
    final int? railSelectedIndex =
        (!isShortcutRouteActive && selectedVisibleIndex >= 0)
            ? selectedVisibleIndex
            : null;
    final hasMobileTab = mobileSelectedVisibleIndex >= 0;
    final safeMobileSelectedIndex =
        hasMobileTab ? mobileSelectedVisibleIndex : 0;
    final rawWidth = MediaQuery.sizeOf(context).width;
    if (rawWidth > 0) {
      _lastNonZeroWidth = rawWidth;
    }
    final viewportWidth = rawWidth > 0 ? rawWidth : _lastNonZeroWidth;

    final Widget shellBody;
    if (viewportWidth >= AppBreakpoints.compactDesktop) {
      shellBody = _buildDesktopLayout(
        context,
        destinations,
        railSelectedIndex,
        isNarrowDesktop: viewportWidth < AppBreakpoints.desktop,
        isNewEpisodesEnabled: isNewEpisodesEnabled,
        isScheduleEnabled: isScheduleEnabled,
        isUpcomingEnabled: isUpcomingEnabled,
      );
    } else if (viewportWidth >= AppBreakpoints.mobile) {
      shellBody = _buildTabletLayout(context, destinations, railSelectedIndex);
    } else {
      shellBody = _buildMobileLayout(
        context,
        mobileDestinations,
        safeMobileSelectedIndex,
        hasSelectedTab: hasMobileTab,
        showBottomNav: isRootTabRoute,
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
        child: _ShellAmbientBackdrop(
          currentBranch: currentBranch,
          isRootTabRoute: isRootTabRoute,
          child: shellBody,
        ),
      ),
    );
  }

  Widget _buildDesktopLayout(
    BuildContext context,
    List<_NavDestination> destinations,
    int? selectedIndex, {
    bool isNarrowDesktop = false,
    bool isNewEpisodesEnabled = true,
    bool isScheduleEnabled = true,
    bool isUpcomingEnabled = true,
  }) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final isAutoCollapsed = _isCollapsed || isNarrowDesktop;
    final sidebarWidth = isAutoCollapsed ? 66.0 : 182.0;
    final isDark = theme.brightness == Brightness.dark;
    final glassEnabled = AppSurfaces.isGlassEnabled(context);
    final reducedMotion = AniSurfaceStyle.isReducedMotion(context);
    final maxDockHeight =
        (MediaQuery.sizeOf(context).height - 20).clamp(180.0, double.infinity);

    return BackdropGroup(
      child: Scaffold(
        body: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 10, 0, 10),
            child: RepaintBoundary(
              child: AnimatedContainer(
                key: const Key('desktop_sidebar_dock'),
                duration: reducedMotion
                    ? Duration.zero
                    : const Duration(milliseconds: 240),
                curve: Curves.easeOutCubic,
                width: sidebarWidth,
                height: maxDockHeight,
                constraints: BoxConstraints(maxHeight: maxDockHeight),
                  decoration: BoxDecoration(
                    color: isDark
                        ? colorScheme.surfaceContainerLowest.withValues(
                            alpha: glassEnabled ? 0.84 : 1.0,
                          )
                        : colorScheme.surfaceContainerLow.withValues(
                            alpha: glassEnabled ? 0.94 : 1.0,
                          ),
                    borderRadius: AniSurfaceStyle.cardBorderRadiusOf(context),
                    border: Border.all(
                      color: colorScheme.outlineVariant.withValues(
                        alpha: isDark ? 0.24 : 0.30,
                      ),
                      width: 1,
                    ),
                    boxShadow: AppShadows.customGlow(
                      context,
                      color: Colors.black,
                      alpha: isDark ? 0.28 : 0.08,
                      blurRadius: 18,
                      spreadRadius: -4,
                      offset: const Offset(0, 6),
                    ),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(
                      AniSurfaceStyle.innerRadius(
                        AniSurfaceStyle.cardRadiusOf(context),
                      ),
                    ),
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final effectiveCollapsed =
                            _isCollapsed ||
                            isNarrowDesktop ||
                            constraints.maxWidth < 148;
                        return Column(
                          mainAxisSize: MainAxisSize.max,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            // Slim Brand Header
                            Padding(
                              padding: EdgeInsets.fromLTRB(
                                effectiveCollapsed ? 8 : 10,
                                8,
                                effectiveCollapsed ? 8 : 6,
                                7,
                              ),
                              child: Row(
                                mainAxisAlignment: effectiveCollapsed
                                    ? MainAxisAlignment.center
                                    : MainAxisAlignment.spaceBetween,
                                children: [
                                  if (effectiveCollapsed)
                                    const AniBrandMark(
                                      iconSize: 28,
                                      padding: 0,
                                    )
                                  else ...[
                                    Expanded(
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          const AniBrandMark(
                                            iconSize: 26,
                                            padding: 0,
                                          ),
                                          const SizedBox(width: 7),
                                          Flexible(
                                            child: Text(
                                              AppConstants.appName,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: theme.textTheme.titleSmall
                                                  ?.copyWith(
                                                    fontSize: 13.5,
                                                    fontWeight: FontWeight.w800,
                                                    letterSpacing: -0.3,
                                                  ),
                                            ),
                                          ),
                                          if (ref.watch(
                                            authStateProvider.select(
                                              (s) =>
                                                  s is Authenticated &&
                                                  s.user.canUseSupporterEmblems,
                                            ),
                                          )) ...[
                                            const SizedBox(width: 5),
                                            Container(
                                              key: const Key('brand_pro_badge'),
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 5,
                                                vertical: 1.5,
                                              ),
                                              decoration: BoxDecoration(
                                                color: const Color(0xFFF59E0B)
                                                    .withValues(alpha: 0.16),
                                                borderRadius:
                                                    BorderRadius.circular(5),
                                                border: Border.all(
                                                  color: const Color(0xFFF59E0B)
                                                      .withValues(alpha: 0.5),
                                                  width: 0.8,
                                                ),
                                              ),
                                              child: const Text(
                                                'PRO',
                                                softWrap: false,
                                                maxLines: 1,
                                                style: TextStyle(
                                                  fontSize: 9,
                                                  fontWeight: FontWeight.w800,
                                                  letterSpacing: 0.5,
                                                  color: Color(0xFFD97706),
                                                ),
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                    IconButton(
                                      iconSize: 16,
                                      padding: EdgeInsets.zero,
                                      constraints: const BoxConstraints(
                                        minWidth: 24,
                                        minHeight: 24,
                                      ),
                                      icon: Icon(
                                        Symbols.menu_open,
                                        color: colorScheme.onSurfaceVariant,
                                      ),
                                      tooltip: context.l10n.collapseSidebar,
                                      onPressed: () =>
                                          setState(() => _isCollapsed = true),
                                    ),
                                  ],
                                ],
                              ),
                            ),

                            Divider(
                              height: 1,
                              thickness: 1,
                              color: colorScheme.outlineVariant.withValues(
                                alpha: 0.16,
                              ),
                            ),

                            // Navigation Items (fills upper space; footer stays anchored at bottom)
                            Expanded(
                              child: SingleChildScrollView(
                                padding: EdgeInsets.symmetric(
                                  horizontal: context.aniSpacing.sm,
                                  vertical: context.aniSpacing.sm - 1.0,
                                ),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    for (int i = 0; i < destinations.length; i++) ...[
                                      if (i > 0) SizedBox(height: context.aniSpacing.xs + 1.0),
                                      _buildSidebarButton(
                                        context,
                                        title: destinations[i].title,
                                        icon: destinations[i].icon,
                                        iconBuilder: destinations[i].iconBuilder,
                                        tooltip: destinations[i].tooltip,
                                        isSelected: i == selectedIndex,
                                        isCollapsed: effectiveCollapsed,
                                        onTap: () =>
                                            _onTap(destinations[i].branchIndex),
                                      ),
                                    ],
                                    if (isNewEpisodesEnabled ||
                                        isScheduleEnabled ||
                                        isUpcomingEnabled) ...[
                                      Padding(
                                        padding: EdgeInsets.symmetric(
                                          vertical: 8,
                                          horizontal: effectiveCollapsed ? 6 : 2,
                                        ),
                                        child: Divider(
                                          height: 1,
                                          thickness: 1,
                                          color: colorScheme.outlineVariant.withValues(
                                            alpha: 0.2,
                                          ),
                                        ),
                                      ),
                                      if (!effectiveCollapsed)
                                        Padding(
                                          padding: const EdgeInsets.fromLTRB(6, 0, 6, 5),
                                          child: Align(
                                            alignment: Alignment.centerLeft,
                                            child: Text(
                                              'SHORTCUTS',
                                              style: theme.textTheme.labelSmall?.copyWith(
                                                fontSize: 9.5,
                                                fontWeight: FontWeight.w800,
                                                letterSpacing: 0.9,
                                                color: colorScheme.onSurfaceVariant
                                                    .withValues(alpha: 0.72),
                                              ),
                                            ),
                                          ),
                                        ),
                                      if (isNewEpisodesEnabled)
                                        AniNavCard(
                                          key: const Key('desktop_shortcut_new_episodes'),
                                          icon: Symbols.fiber_new,
                                          title: 'New Episodes',
                                          tooltip: 'New Episodes Dropped',
                                          isSelected: widget.currentPath ==
                                              AppRoutes.newEpisodes,
                                          isCollapsed: effectiveCollapsed,
                                          height: 36,
                                          iconSize: 18,
                                          fontSize: 12.5,
                                          onTap: () {
                                            if (widget.currentPath !=
                                                AppRoutes.newEpisodes) {
                                              context.push(AppRoutes.newEpisodes);
                                            }
                                          },
                                        ),
                                      if (isNewEpisodesEnabled &&
                                          (isScheduleEnabled || isUpcomingEnabled))
                                        SizedBox(height: context.aniSpacing.xs + 1.0),
                                      if (isScheduleEnabled)
                                        AniNavCard(
                                          key: const Key('desktop_shortcut_schedule'),
                                          icon: Symbols.calendar_month,
                                          title: context.l10n.scheduleAiringCalendar,
                                          tooltip: context.l10n.scheduleAiringCalendar,
                                          isSelected:
                                              widget.currentPath == AppRoutes.schedule,
                                          isCollapsed: effectiveCollapsed,
                                          height: 36,
                                          iconSize: 18,
                                          fontSize: 12.5,
                                          onTap: () {
                                            if (widget.currentPath != AppRoutes.schedule) {
                                              context.push(AppRoutes.schedule);
                                            }
                                          },
                                        ),
                                      if (isScheduleEnabled && isUpcomingEnabled)
                                        SizedBox(height: context.aniSpacing.xs + 1.0),
                                      if (isUpcomingEnabled)
                                        AniNavCard(
                                          key: const Key('desktop_shortcut_upcoming'),
                                          icon: Symbols.upcoming,
                                          title: 'Upcoming',
                                          tooltip: 'Upcoming Anime',
                                          isSelected: widget.currentPath
                                              .startsWith(AppRoutes.upcoming),
                                          isCollapsed: effectiveCollapsed,
                                          height: 36,
                                          iconSize: 18,
                                          fontSize: 12.5,
                                          onTap: () {
                                            if (!widget.currentPath
                                                .startsWith(AppRoutes.upcoming)) {
                                              context.push(AppRoutes.upcoming);
                                            }
                                          },
                                        ),
                                    ],
                                  ],
                                ),
                              ),
                            ),

                            Divider(
                              height: 1,
                              thickness: 1,
                              color: colorScheme.outlineVariant.withValues(
                                alpha: 0.16,
                              ),
                            ),

                            // Persistent Profile Card (Avatar + Username + Quick Change) & Theme Toggle
                            Padding(
                              padding: const EdgeInsets.fromLTRB(8, 7, 8, 8),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  DesktopSidebarProfileCard(
                                    isCollapsed: effectiveCollapsed,
                                  ),
                                  const SizedBox(height: 6),
                                  _buildSidebarUtilityButton(
                                    context,
                                    icon: isDark
                                        ? Symbols.light_mode
                                        : Symbols.dark_mode,
                                    title: isDark
                                        ? context.l10n.appearanceLightMode
                                        : context.l10n.appearanceDarkMode,
                                    tooltip: isDark
                                        ? context.l10n.appearanceLightMode
                                        : context.l10n.appearanceDarkMode,
                                    isCollapsed: effectiveCollapsed,
                                    onTap: () {
                                      ref
                                          .read(themeModeProvider.notifier)
                                          .setThemeMode(
                                            isDark
                                                ? ThemeMode.light
                                                : ThemeMode.dark,
                                          );
                                    },
                                  ),
                                  if (effectiveCollapsed &&
                                      _isCollapsed &&
                                      !isNarrowDesktop) ...[
                                    const SizedBox(height: 5),
                                    AniNavCard(
                                      icon: Symbols.chevron_right,
                                      title: context.l10n.expandSidebar,
                                      tooltip: context.l10n.expandSidebar,
                                      isCollapsed: true,
                                      height: 34,
                                      iconSize: 17,
                                      onTap: () =>
                                          setState(() => _isCollapsed = false),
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
      ),
    );
  }

  Widget _buildSidebarButton(
    BuildContext context, {
    required String title,
    required IconData icon,
    Widget Function(BuildContext context, Color color, bool selected, double size)? iconBuilder,
    required String tooltip,
    required bool isSelected,
    required bool isCollapsed,
    required VoidCallback onTap,
  }) {
    return AniNavCard(
      icon: icon,
      iconBuilder: iconBuilder,
      title: title,
      tooltip: tooltip,
      isSelected: isSelected,
      isCollapsed: isCollapsed,
      height: 36,
      iconSize: 18,
      fontSize: 12.5,
      onTap: onTap,
    );
  }

  Widget _buildSidebarUtilityButton(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String tooltip,
    required bool isCollapsed,
    required VoidCallback onTap,
  }) {
    return AniNavCard(
      icon: icon,
      title: title,
      tooltip: tooltip,
      isCollapsed: isCollapsed,
      height: 34,
      iconSize: 17,
      fontSize: 12.0,
      onTap: onTap,
    );
  }

  Widget _buildTabletLayout(
    BuildContext context,
    List<_NavDestination> destinations,
    int? selectedIndex,
  ) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final screen = ScreenContext.of(context);

    return BackdropGroup(
      child: Scaffold(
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
                        IconButton(
                          tooltip: isDark
                              ? context.l10n.appearanceLightMode
                              : context.l10n.appearanceDarkMode,
                          icon: Icon(
                            isDark ? Symbols.light_mode : Symbols.dark_mode,
                            size: 20,
                            color: colorScheme.onSurfaceVariant,
                          ),
                          onPressed: () {
                            ref.read(themeModeProvider.notifier).setThemeMode(
                                  isDark ? ThemeMode.light : ThemeMode.dark,
                                );
                          },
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
                      icon: d.iconBuilder != null
                          ? Builder(
                              builder: (ctx) => d.iconBuilder!(
                                ctx,
                                theme.colorScheme.onSurfaceVariant,
                                false,
                                22,
                              ),
                            )
                          : Icon(d.icon),
                      selectedIcon: d.iconBuilder != null
                          ? Builder(
                              builder: (ctx) => d.iconBuilder!(
                                ctx,
                                theme.colorScheme.primary,
                                true,
                                22,
                              ),
                            )
                          : Icon(d.icon, fill: 1),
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
      ),
    );
  }

  Widget _buildMobileLayout(
    BuildContext context,
    List<_NavDestination> destinations,
    int selectedIndex, {
    bool hasSelectedTab = true,
    bool showBottomNav = true,
  }) {
    final theme = Theme.of(context);
    final screen = ScreenContext.viewportOf(context);
    final navHeight = screen.isShortViewport ? 52.0 : 58.0;
    final enableBottomBlur =
        AppSurfaces.isGlassEnabled(context) &&
        PlatformGuard.allowPersistentChromeBlur &&
        !AppShadows.isWebPlatform;

    Widget buildBottomBar() {
      final navBar = NavigationBarTheme(
        data: theme.navigationBarTheme.copyWith(
          height: navHeight,
          indicatorColor: hasSelectedTab ? null : Colors.transparent,
        ),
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
          onDestinationSelected: (visibleIdx) =>
              _onTap(destinations[visibleIdx].branchIndex),
          destinations: destinations
              .map(
                (d) => NavigationDestination(
                  icon: d.iconBuilder != null
                      ? Builder(
                          builder: (ctx) => d.iconBuilder!(
                            ctx,
                            theme.colorScheme.onSurfaceVariant,
                            false,
                            22,
                          ),
                        )
                      : Icon(d.icon),
                  selectedIcon: d.iconBuilder != null
                      ? Builder(
                          builder: (ctx) => d.iconBuilder!(
                            ctx,
                            hasSelectedTab
                                ? theme.colorScheme.primary
                                : theme.colorScheme.onSurfaceVariant,
                            hasSelectedTab,
                            22,
                          ),
                        )
                      : Icon(d.icon, fill: hasSelectedTab ? 1 : 0),
                  label: d.title,
                ),
              )
              .toList(),
        ),
      );

      if (!enableBottomBlur) {
        return RepaintBoundary(child: navBar);
      }

      return RepaintBoundary(
        child: ClipRect(
          child: AppSurfaces.buildBackdropFilter(
            context,
            enabled: true,
            sigma: AppSurfaces.platformOverlayBlurSigma,
            child: navBar,
          ),
        ),
      );
    }

    return BackdropGroup(
      child: Scaffold(
        body: RepaintBoundary(
          child: _buildShellContent(context),
        ),
        bottomNavigationBar:
            (!showBottomNav || ScreenContext.isKeyboardVisibleOf(context))
                ? null
                : buildBottomBar(),
      ),
    );
  }
}

class _ActivityStatusPill extends ConsumerWidget {
  const _ActivityStatusPill();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hasActive = ref.watch(hasActiveTasksProvider);
    final latestTitle = ref.watch(
      latestActiveTaskProvider.select((t) => t?.title),
    );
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
              borderRadius: AniSurfaceStyle.toastBorderRadiusOf(context),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6.5),
                decoration: BoxDecoration(
                  color: isDark
                      ? colorScheme.surfaceContainerHigh.withValues(alpha: 0.92)
                      : colorScheme.surface.withValues(alpha: 0.94),
                  borderRadius: AniSurfaceStyle.toastBorderRadiusOf(context),
                  border: Border.all(
                    color: colorScheme.primary.withValues(alpha: 0.38),
                    width: 1,
                  ),
                  boxShadow: AppShadows.customGlow(
                    context,
                    color: colorScheme.primary,
                    alpha: 0.22,
                    blurRadius: 10,
                    spreadRadius: 0.5,
                    offset: const Offset(0, 2),
                  ),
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
                      latestTitle ?? context.l10n.backgroundActivity,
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

/// Isolates ambient slide/watchlist tint subscriptions from [MainShell] so
/// HeroSlideshow transitions never rebuild navigation chrome or active screens.
class _ShellAmbientBackdrop extends ConsumerWidget {
  final int currentBranch;
  final bool isRootTabRoute;
  final Widget child;

  const _ShellAmbientBackdrop({
    required this.currentBranch,
    required this.isRootTabRoute,
    required this.child,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final discoverAccentUrl = currentBranch == 0 && isRootTabRoute
        ? ref.watch(ambientDiscoverImageUrlProvider)
        : null;
    final watchlistAccent = currentBranch == 3 && isRootTabRoute
        ? ref.watch(ambientWatchlistTintProvider)
        : null;

    return AmbientGlassSurface(
      accentImageUrl: discoverAccentUrl,
      primaryAccent: watchlistAccent,
      child: child,
    );
  }
}
