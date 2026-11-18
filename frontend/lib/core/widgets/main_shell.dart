import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/constants/app_constants.dart';
import 'package:anitrack/core/providers/activity_provider.dart';
import 'package:anitrack/core/providers/data_sync_provider.dart';
import 'package:anitrack/core/providers/feature_flags_provider.dart';
import 'package:anitrack/core/theme/app_transitions.dart';
import 'package:anitrack/core/services/app_background_manager.dart';
import 'package:anitrack/core/theme/theme_provider.dart';
import 'package:anitrack/core/utils/screen_context.dart';
import 'package:anitrack/shared/design_system/ani_brand_mark.dart';
import 'package:anitrack/shared/design_system/in_app_notification.dart';
import 'package:anitrack/shared/widgets/activity_center_sheet.dart';
import 'package:anitrack/shared/widgets/glass_container.dart';
import 'package:anitrack/shared/widgets/launch_ad_dialog.dart';

typedef _NavDestination = ({
  int branchIndex,
  String title,
  IconData icon,
  String tooltip,
});

class MainShell extends ConsumerStatefulWidget {
  final StatefulNavigationShell navigationShell;

  const MainShell({
    super.key,
    required this.navigationShell,
  });

  @override
  ConsumerState<MainShell> createState() => _MainShellState();
}

class _MainShellState extends ConsumerState<MainShell> {
  bool _isCollapsed = false;
  DateTime? _lastBackPressAt;
  bool _showScrollToTop = false;
  ScrollPosition? _activeScrollPosition;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      LaunchAdDialog.checkAndShow(context, ref);
    });
  }

  void _onTap(int index) {
    if (_showScrollToTop) {
      setState(() => _showScrollToTop = false);
    }
    _activeScrollPosition = null;
    widget.navigationShell.goBranch(
      index,
      initialLocation: index == widget.navigationShell.currentIndex,
    );
    ref.read(dataSyncProvider.notifier).checkAndSync(
          reason: 'navigation_tab_switch',
          minInterval: const Duration(seconds: 5),
        );
  }

  void _handlePopInvoked(bool didPop, Object? result) {
    if (didPop) return;
    if (widget.navigationShell.currentIndex != 0) {
      _onTap(0);
      return;
    }
    final now = DateTime.now();
    if (_lastBackPressAt == null ||
        now.difference(_lastBackPressAt!) > const Duration(seconds: 2)) {
      _lastBackPressAt = now;
      InAppNotification.info(
        context,
        'AniTrack is running in the background',
        duration: const Duration(seconds: 2),
      );
      AppBackgroundManager.moveToBackground();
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
          AniShellBranchTransition(
            activeIndex: widget.navigationShell.currentIndex,
            child: widget.navigationShell,
          ),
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
                    message: 'Back to top',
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

  List<_NavDestination> _getDestinations(FeatureFlagsState flags) {
    return [
      (
        branchIndex: 0,
        title: 'Discover',
        icon: Symbols.explore,
        tooltip: 'Discover & Trending',
      ),
      if (flags.isFeedEnabled)
        (
          branchIndex: 1,
          title: 'Feed',
          icon: Symbols.newspaper,
          tooltip: 'Anime News & Official Feed',
        ),
      if (flags.isSocialEnabled)
        (
          branchIndex: 2,
          title: 'Social',
          icon: Symbols.forum,
          tooltip: 'Community Lounge & Rich Posts',
        ),
      (
        branchIndex: 3,
        title: 'Search',
        icon: Symbols.travel_explore,
        tooltip: 'Search Anime Universe',
      ),
      (
        branchIndex: 4,
        title: 'My List',
        icon: Symbols.video_library,
        tooltip: 'My Anime Watchlist',
      ),
      (
        branchIndex: 5,
        title: 'Profile',
        icon: Symbols.sentiment_very_satisfied,
        tooltip: 'Profile & Settings',
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final flags = ref.watch(featureFlagsProvider);
    final destinations = _getDestinations(flags);
    final currentBranch = widget.navigationShell.currentIndex;
    final selectedVisibleIndex = destinations.indexWhere((d) => d.branchIndex == currentBranch);

    if (selectedVisibleIndex < 0 && (currentBranch == 1 || currentBranch == 2)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          widget.navigationShell.goBranch(0);
        }
      });
    }

    final safeSelectedIndex = selectedVisibleIndex >= 0 ? selectedVisibleIndex : 0;
    final screen = ScreenContext.of(context);

    final Widget shellBody;
    if (screen.isDesktop) {
      shellBody = _buildDesktopLayout(context, destinations, safeSelectedIndex);
    } else if (screen.isTablet) {
      shellBody = _buildTabletLayout(context, destinations, safeSelectedIndex);
    } else {
      shellBody = _buildMobileLayout(context, destinations, safeSelectedIndex);
    }

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: _handlePopInvoked,
      child: shellBody,
    );
  }

  Widget _buildDesktopLayout(
    BuildContext context,
    List<_NavDestination> destinations,
    int selectedIndex,
  ) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final themeMode = ref.watch(themeModeProvider);
    final hasActiveTasks = ref.watch(hasActiveTasksProvider);

    final sidebarWidth = _isCollapsed ? 68.0 : 200.0;

    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      body: Row(
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeInOutCubic,
            width: sidebarWidth,
            decoration: BoxDecoration(
              boxShadow: AppShadows.elevation1(context),
            ),
            child: ClipRect(
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
                child: Container(
                  decoration: BoxDecoration(
                    color: isDark
                        ? colorScheme.surfaceContainerLow.withValues(alpha: 0.90)
                        : colorScheme.surface.withValues(alpha: 0.92),
                    border: Border(
                      right: BorderSide(
                        color: isDark
                            ? Colors.white.withValues(alpha: 0.08)
                            : Colors.black.withValues(alpha: 0.07),
                        width: 1,
                      ),
                    ),
                  ),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final effectiveCollapsed = _isCollapsed || constraints.maxWidth < 145;
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // Header / Branding
                          Padding(
                            padding: EdgeInsets.fromLTRB(
                              effectiveCollapsed ? 14 : 16,
                              16,
                              effectiveCollapsed ? 14 : 10,
                              14,
                            ),
                            child: Row(
                              mainAxisAlignment: effectiveCollapsed
                                  ? MainAxisAlignment.center
                                  : MainAxisAlignment.spaceBetween,
                              children: [
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const AniBrandMark(iconSize: 18, padding: 7),
                                    if (!effectiveCollapsed) ...[
                                      const SizedBox(width: 10),
                                      Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(
                                            AppConstants.appName,
                                            style: theme.textTheme.titleMedium?.copyWith(
                                              fontWeight: FontWeight.w800,
                                              letterSpacing: -0.3,
                                            ),
                                          ),
                                          Text(
                                            'ANIME TRACKER',
                                            style: TextStyle(
                                              fontSize: 8.5,
                                              fontWeight: FontWeight.w700,
                                              letterSpacing: 1.2,
                                              color: colorScheme.primary,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ],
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
                                    tooltip: 'Collapse sidebar',
                                    onPressed: () => setState(() => _isCollapsed = true),
                                  ),
                              ],
                            ),
                          ),

                          const Divider(height: 1, thickness: 1),
                          const SizedBox(height: 6),

                          // Navigation Items
                          Expanded(
                            child: ListView.builder(
                              padding: EdgeInsets.zero,
                              itemCount: destinations.length,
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

                          // Footer Utilities (Theme Toggle & Collapse Control)
                          const Divider(height: 1, thickness: 1),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                            child: Column(
                              children: [
                                _buildSidebarUtilityButton(
                                  context,
                                  icon: hasActiveTasks
                                      ? Symbols.sync
                                      : Symbols.cloud_sync,
                                  title: hasActiveTasks ? 'Syncing...' : 'Activity Center',
                                  tooltip: 'Background Activity Center',
                                  isCollapsed: effectiveCollapsed,
                                  onTap: () => ActivityCenterSheet.show(context),
                                ),
                                const SizedBox(height: 4),
                                _buildSidebarUtilityButton(
                                  context,
                                  icon: themeMode == ThemeMode.light
                                      ? Symbols.light_mode
                                      : Symbols.dark_mode,
                                  title: themeMode == ThemeMode.light
                                      ? 'Light Theme'
                                      : 'Dark Theme',
                                  tooltip: 'Switch appearance',
                                  isCollapsed: effectiveCollapsed,
                                  onTap: () {
                                    final next = themeMode == ThemeMode.light
                                        ? ThemeMode.dark
                                        : ThemeMode.light;
                                    ref.read(themeModeProvider.notifier).setThemeMode(next);
                                  },
                                ),

                                if (effectiveCollapsed && _isCollapsed) ...[
                                  const SizedBox(height: 4),
                                  IconButton(
                                    iconSize: 18,
                                    icon: Icon(
                                      Symbols.chevron_right,
                                      color: colorScheme.onSurfaceVariant,
                                    ),
                                    tooltip: 'Expand sidebar',
                                    onPressed: () => setState(() => _isCollapsed = false),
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
      child: _buildShellContent(context),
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
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    Widget buttonContent = Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(9),
        hoverColor: colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
        child: AnimatedContainer(
          duration: AppMotion.tabDuration,
          curve: AppMotion.enterCurve,
          height: 40,
          margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 2.5),
          padding: EdgeInsets.symmetric(
            horizontal: isCollapsed ? 0 : 10,
          ),
          decoration: BoxDecoration(
            color: isSelected
                ? colorScheme.primary.withValues(alpha: 0.16)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(9),
            border: Border.all(
              color: isSelected
                  ? colorScheme.primary.withValues(alpha: 0.4)
                  : Colors.transparent,
              width: 1,
            ),
          ),
          child: Row(
            mainAxisAlignment:
                isCollapsed ? MainAxisAlignment.center : MainAxisAlignment.start,
            children: [
              if (!isCollapsed)
                AnimatedContainer(
                  duration: AppMotion.tabDuration,
                  curve: AppMotion.enterCurve,
                  width: isSelected ? 3.5 : 0,
                  height: isSelected ? 16 : 0,
                  margin: EdgeInsets.only(right: isSelected ? 8 : 0),
                  decoration: BoxDecoration(
                    color: colorScheme.primary,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              Icon(
                icon,
                size: 20,
                fill: isSelected ? 1 : 0,
                color: isSelected ? colorScheme.primary : colorScheme.onSurfaceVariant,
              ),
              if (!isCollapsed) ...[
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: isSelected
                          ? colorScheme.primary
                          : colorScheme.onSurface,
                      fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                      fontSize: 13.5,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );

    if (isCollapsed) {
      return Tooltip(
        message: tooltip,
        waitDuration: const Duration(milliseconds: 250),
        child: buttonContent,
      );
    }
    return buttonContent;
  }

  Widget _buildSidebarUtilityButton(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String tooltip,
    required bool isCollapsed,
    required VoidCallback onTap,
  }) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    Widget button = Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        hoverColor: colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
        child: Container(
          height: 36,
          padding: EdgeInsets.symmetric(horizontal: isCollapsed ? 0 : 8),
          child: Row(
            mainAxisAlignment:
                isCollapsed ? MainAxisAlignment.center : MainAxisAlignment.start,
            children: [
              Icon(
                icon,
                size: 18,
                color: colorScheme.onSurfaceVariant,
              ),
              if (!isCollapsed) ...[
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    title,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );

    if (isCollapsed) {
      return Tooltip(
        message: tooltip,
        waitDuration: const Duration(milliseconds: 250),
        child: button,
      );
    }
    return button;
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
                    child: Tooltip(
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
                  ),
                ),
              ),
              leading: Padding(
                padding: EdgeInsets.symmetric(vertical: screen.isShortViewport ? 4 : 12),
                child: const AniBrandMark(iconSize: 20, padding: 8),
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
            child: _buildShellContent(context),
          ),
        ],
      ),
    );
  }

  Widget _buildMobileLayout(
    BuildContext context,
    List<_NavDestination> destinations,
    int selectedIndex,
  ) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final screen = ScreenContext.of(context);
    final navHeight = screen.isShortViewport ? 52.0 : 58.0;

    return Scaffold(
      body: _buildShellContent(context),
      bottomNavigationBar: screen.isKeyboardVisible
          ? null
          : ClipRect(
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
                child: NavigationBarTheme(
                  data: theme.navigationBarTheme.copyWith(height: navHeight),
                  child: NavigationBar(
                    height: navHeight,
                    labelBehavior: screen.isCompactMobile
                        ? NavigationDestinationLabelBehavior.onlyShowSelected
                        : NavigationDestinationLabelBehavior.alwaysShow,
                    backgroundColor: isDark
                        ? theme.colorScheme.surfaceContainerLow.withValues(alpha: 0.90)
                        : theme.colorScheme.surface.withValues(alpha: 0.92),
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
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: colorScheme.primary,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      latestTask?.title ?? 'Background Activity...',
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
