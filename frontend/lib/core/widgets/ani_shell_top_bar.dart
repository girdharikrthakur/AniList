import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/constants/app_breakpoints.dart';
import 'package:anitrack/core/constants/regions.dart';
import 'package:anitrack/core/l10n/app_locale.dart';
import 'package:anitrack/core/providers/feature_flags_provider.dart';
import 'package:anitrack/core/providers/shell_top_bar_provider.dart';
import 'package:anitrack/core/router/routes.dart';
import 'package:anitrack/core/theme/app_transitions.dart';
import 'package:anitrack/core/utils/platform_guard.dart';
import 'package:anitrack/core/utils/screen_context.dart';
import 'package:anitrack/features/auth/providers/auth_state_provider.dart';
import 'package:anitrack/features/auth/widgets/profile_setup_fields.dart';
import 'package:anitrack/features/community/providers/community_provider.dart';
import 'package:anitrack/features/scrobble/providers/scrobble_provider.dart';
import 'package:anitrack/features/scrobble/widgets/scrobble_activity_sheet.dart';
import 'package:anitrack/features/search/widgets/anime_search_command_palette.dart';
import 'package:anitrack/features/watchlist/providers/watchlist_provider.dart';
import 'package:anitrack/features/watchlist/screens/watchlist_screen.dart';
import 'package:anitrack/shared/design_system/design_system.dart';
import 'package:anitrack/shared/widgets/anime_reminder_bell.dart';

/// Propagates the compact floating top-bar clearance to root tab views so
/// initial content begins below the bar and scrolls smoothly underneath it.
class AniShellTopBarScope extends InheritedWidget {
  final double topClearance;

  const AniShellTopBarScope({
    super.key,
    required this.topClearance,
    required super.child,
  });

  static double clearanceOf(BuildContext context) {
    return context
            .dependOnInheritedWidgetOfExactType<AniShellTopBarScope>()
            ?.topClearance ??
        0.0;
  }

  @override
  bool updateShouldNotify(AniShellTopBarScope oldWidget) =>
      oldWidget.topClearance != topClearance;
}

enum _ProfileMenuAction {
  viewProfile,
  allSettings,
  logout,
  signIn,
  register,
}

Future<void> _confirmShellLogout(BuildContext context, WidgetRef ref) async {
  final confirmed = await showAniDialog<bool>(
    context: context,
    builder: (dCtx) => AniDialog(
      icon: Symbols.logout,
      title: 'Log Out',
      maxWidth: 380,
      actions: [
        AniButton.ghost(
          label: 'Cancel',
          onPressed: () => Navigator.of(dCtx).pop(false),
        ),
        AniButton.destructive(
          label: 'Log Out',
          icon: Symbols.logout,
          onPressed: () => Navigator.of(dCtx).pop(true),
        ),
      ],
      child: const Text(
        'Sign out of your AniTrack account on this device?',
      ),
    ),
  );
  if (confirmed != true) return;
  await ref.read(authStateProvider.notifier).logout();
  if (!context.mounted) return;
  InAppNotification.info(context, 'Signed out successfully.');
}

/// Shared account menu trigger used in Mobile/Tablet [AniShellTopBar] and Desktop sidebar header.
class ShellAccountMenuButton extends ConsumerWidget {
  final Widget? customChild;
  final Offset menuOffset;
  final VoidCallback? onMenuOpened;
  final VoidCallback? onMenuClosed;

  const ShellAccountMenuButton({
    super.key,
    this.customChild,
    this.menuOffset = const Offset(0, 38),
    this.onMenuOpened,
    this.onMenuClosed,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final currentUser = ref.watch(currentUserProvider);

    return PopupMenuButton<_ProfileMenuAction>(
      tooltip: currentUser != null
          ? '${currentUser.username} menu'
          : 'Account menu',
      offset: menuOffset,
      menuPadding: const EdgeInsets.symmetric(vertical: 4),
      color: isDark ? cs.surfaceContainerHigh : cs.surface,
      shape: RoundedRectangleBorder(
        borderRadius: AniSurfaceStyle.menuBorderRadiusOf(context),
        side: BorderSide(
          color: cs.outlineVariant.withValues(alpha: 0.35),
          width: 1,
        ),
      ),
      onOpened: onMenuOpened,
      onCanceled: onMenuClosed,
      onSelected: (action) {
        onMenuClosed?.call();
        switch (action) {
          case _ProfileMenuAction.viewProfile:
            if (currentUser != null) {
              context.push(AppRoutes.userProfileRoute(currentUser.username));
            }
          case _ProfileMenuAction.allSettings:
            final loc = GoRouterState.of(context).uri.path;
            if (loc != AppRoutes.profile) {
              context.push(AppRoutes.profile);
            }
          case _ProfileMenuAction.logout:
            _confirmShellLogout(context, ref);
          case _ProfileMenuAction.signIn:
            context.push(AppRoutes.login);
          case _ProfileMenuAction.register:
            context.push(AppRoutes.register);
        }
      },
      itemBuilder: (menuCtx) {
        if (currentUser != null) {
          return [
            PopupMenuItem<_ProfileMenuAction>(
              enabled: false,
              height: 40,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    currentUser.username,
                    style: theme.textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: cs.onSurface,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    currentUser.countryCode != null
                        ? '${currentUser.email} · ${AniRegions.labelFor(currentUser.countryCode)}'
                        : currentUser.email,
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontSize: 10.5,
                      color: cs.onSurfaceVariant,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            const PopupMenuDivider(height: 4),
            const PopupMenuItem<_ProfileMenuAction>(
              value: _ProfileMenuAction.viewProfile,
              height: 34,
              padding: EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                children: [
                  Icon(Symbols.account_circle, size: 16),
                  SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      'View Profile',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w500),
                    ),
                  ),
                ],
              ),
            ),
            const PopupMenuItem<_ProfileMenuAction>(
              value: _ProfileMenuAction.allSettings,
              height: 34,
              padding: EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                children: [
                  Icon(Symbols.settings, size: 16),
                  SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      'App Settings',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w500),
                    ),
                  ),
                ],
              ),
            ),
            const PopupMenuDivider(height: 4),
            PopupMenuItem<_ProfileMenuAction>(
              value: _ProfileMenuAction.logout,
              height: 34,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                children: [
                  Icon(Symbols.logout, size: 16, color: cs.error),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      'Log Out',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: cs.error,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ];
        }
        return const [
          PopupMenuItem<_ProfileMenuAction>(
            value: _ProfileMenuAction.signIn,
            height: 34,
            padding: EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: [
                Icon(Symbols.login, size: 16),
                SizedBox(width: 8),
                Flexible(
                  child: Text(
                    'Sign In',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w500),
                  ),
                ),
              ],
            ),
          ),
          PopupMenuItem<_ProfileMenuAction>(
            value: _ProfileMenuAction.register,
            height: 34,
            padding: EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: [
                Icon(Symbols.person_add, size: 16),
                SizedBox(width: 8),
                Flexible(
                  child: Text(
                    'Create Account',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w500),
                  ),
                ),
              ],
            ),
          ),
          PopupMenuDivider(height: 4),
          PopupMenuItem<_ProfileMenuAction>(
            value: _ProfileMenuAction.allSettings,
            height: 34,
            padding: EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: [
                Icon(Symbols.settings, size: 16),
                SizedBox(width: 8),
                Flexible(
                  child: Text(
                    'App Settings',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w500),
                  ),
                ),
              ],
            ),
          ),
        ];
      },
      child: customChild ??
          Container(
            padding: const EdgeInsets.fromLTRB(3, 2, 7, 2),
            decoration: BoxDecoration(
              color: cs.surfaceContainerHighest.withValues(
                alpha: isDark ? 0.52 : 0.70,
              ),
              borderRadius: AniSurfaceStyle.toastBorderRadiusOf(context),
              border: Border.all(
                color: cs.outlineVariant.withValues(alpha: 0.28),
                width: 0.9,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const AniBrandMark(
                  key: Key('shell_topbar_brand_icon'),
                  iconSize: 22,
                  padding: 0,
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    currentUser?.username ?? 'Guest',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                      fontSize: 12.5,
                    ),
                  ),
                ),
                const SizedBox(width: 2),
                Icon(
                  Symbols.keyboard_arrow_down,
                  size: 15,
                  color: cs.onSurfaceVariant,
                ),
              ],
            ),
          ),
    );
  }
}

/// Unified persistent top bar rendered across Mobile, Tablet, and Desktop root views.
///
/// Mobile/Tablet left: User profile image + username menu (Account Settings, Log Out / Sign In).
/// Desktop left: Clean section label (profile menu lives in the Desktop sidebar).
/// Right: Contextual actions for the active screen followed by persistent Search, Bell, and Settings icons.
class AniShellTopBar extends ConsumerWidget {
  final String currentPath;

  const AniShellTopBar({
    super.key,
    required this.currentPath,
  });

  static double contentHeightFor(ScreenContext screen) =>
      (screen.isShortViewport || screen.width < 460) ? 38.0 : 40.0;

  static double totalClearanceFor(BuildContext context) {
    final screen = ScreenContext.viewportOf(context);
    return MediaQuery.paddingOf(context).top + contentHeightFor(screen) + 1.0;
  }

  bool _isCommunityPath(String path) =>
      path == AppRoutes.community ||
      path == AppRoutes.feed ||
      path == AppRoutes.social;

  String _screenLabelFor(
    BuildContext context, {
    required String path,
    required int communityTab,
  }) {
    final l10n = context.l10n;
    if (path == AppRoutes.discover) return l10n.navDiscover;
    if (_isCommunityPath(path)) {
      return communityTab == 1 ? l10n.socialTitle : l10n.feedTitle;
    }
    if (path == AppRoutes.search) return l10n.navSearch;
    if (path == AppRoutes.watchlist) return l10n.watchlistTitle;
    if (path == AppRoutes.goblinList) return 'Goblin List';
    if (path == AppRoutes.goblinConspiracy) return 'Goblin Conspiracy';
    if (path == AppRoutes.profile || path.startsWith('/settings')) {
      return l10n.settingsTitle;
    }
    return '';
  }

  Future<void> _triggerAniListSync(BuildContext context, WidgetRef ref) =>
      WatchlistScreen.triggerAniListSync(context, ref);

  static final ButtonStyle _compactIconStyle = IconButton.styleFrom(
    fixedSize: const Size.square(34),
    minimumSize: const Size.square(34),
    maximumSize: const Size.square(34),
    padding: EdgeInsets.zero,
    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
  );

  List<Widget> _buildContextActions(
    BuildContext context,
    WidgetRef ref, {
    required bool isCompact,
  }) {
    final l10n = context.l10n;
    final cs = Theme.of(context).colorScheme;
    final isAuthenticated = ref.watch(currentUserProvider.select((u) => u != null));

    if (_isCommunityPath(currentPath)) {
      final isSocialEnabled =
          ref.watch(featureFlagsProvider.select((f) => f.isSocialEnabled));
      final activeTab = currentPath == AppRoutes.social
          ? 1
          : (currentPath == AppRoutes.feed
              ? 0
              : ref.watch(communityActiveTabProvider));
      final isFeedTab = activeTab == 0 || !isSocialEnabled;

      return [
        IconButton(
          tooltip: isFeedTab
              ? l10n.feedRefreshTooltip
              : l10n.socialRefreshTooltip,
          style: _compactIconStyle,
          alignment: Alignment.center,
          icon: const Icon(Symbols.refresh, size: 19),
          onPressed: () =>
              ref.read(communityActionsProvider.notifier).forceRefreshFeed(),
        ),
      ];
    }

    if (currentPath == AppRoutes.watchlist) {
      final inlineSearchOpen = ref.watch(watchlistInlineSearchVisibleProvider);
      final pendingScrobble = isAuthenticated
          ? ref.watch(scrobbleProvider.select((s) => s.pendingCount))
          : 0;
      final alLinked = isAuthenticated
          ? (ref.watch(anilistLinkStatusProvider).valueOrNull?.linked == true)
          : false;

      return [
        IconButton(
          tooltip: inlineSearchOpen
              ? l10n.watchlistCloseSearch
              : l10n.watchlistFilterTooltip,
          style: _compactIconStyle,
          alignment: Alignment.center,
          icon: Icon(
            inlineSearchOpen ? Symbols.filter_list_off : Symbols.filter_list,
            size: 20,
            weight: 600,
            color: inlineSearchOpen ? cs.primary : cs.onSurface,
          ),
          onPressed: () {
            ref.read(watchlistInlineSearchVisibleProvider.notifier).state =
                !inlineSearchOpen;
          },
        ),
        if (isAuthenticated && !isCompact)
          IconButton(
            tooltip: 'Auto-Tracking Activity',
            style: _compactIconStyle,
            alignment: Alignment.center,
            icon: Badge(
              isLabelVisible: pendingScrobble > 0,
              label: Text('$pendingScrobble'),
              child: const Icon(Symbols.podcasts, size: 20, weight: 600),
            ),
            onPressed: () => ScrobbleActivitySheet.show(context),
          ),
        if (isAuthenticated && alLinked && !isCompact)
          IconButton(
            tooltip: 'Two-Way Sync with AniList',
            style: _compactIconStyle,
            alignment: Alignment.center,
            icon: const Icon(Symbols.cloud_sync, size: 20, weight: 600),
            onPressed: () => _triggerAniListSync(context, ref),
          ),
        if (isAuthenticated)
          IconButton(
            tooltip: l10n.watchlistRefresh,
            style: _compactIconStyle,
            alignment: Alignment.center,
            icon: const Icon(Symbols.refresh, size: 20, weight: 600),
            onPressed: () =>
                ref.read(watchlistProvider.notifier).fetchWatchlist(force: true),
          ),
      ];
    }

    return const [];
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final screen = ScreenContext.viewportOf(context);
    final notificationsEnabled =
        ref.watch(featureFlagsProvider.select((f) => f.isNotificationsEnabled));
    final userAvatarUrl =
        ref.watch(currentUserProvider.select((u) => u?.avatarUrl));
    final username = ref.watch(currentUserProvider.select((u) => u?.username));
    final isAuthenticated = username != null;
    final communityTab =
        _isCommunityPath(currentPath) ? ref.watch(communityActiveTabProvider) : 0;
    final isCompact = screen.width < 460;
    final showProfileInTopBar = screen.width < AppBreakpoints.compactDesktop;
    final barHeight = contentHeightFor(screen);
    final useGlass = AppSurfaces.isGlassEnabled(context);
    final enableLiveBlur =
        useGlass && PlatformGuard.allowPersistentChromeBlur && !PlatformGuard.isWeb;
    final blurSigma = enableLiveBlur
        ? PlatformGuard.resolvedBlurSigma(
            AppSurfaces.platformOverlayBlurSigma,
            isOverlayOrChrome: true,
          )
        : 0.0;

    final contextLabel = _screenLabelFor(
      context,
      path: currentPath,
      communityTab: communityTab,
    );
    final contextActions = _buildContextActions(
      context,
      ref,
      isCompact: isCompact,
    );

    final isOnSearch = currentPath == AppRoutes.search;
    final isOnSettings =
        currentPath == AppRoutes.profile || currentPath.startsWith('/settings');

    Widget barBody = Container(
      key: const Key('ani_shell_top_bar_surface'),
      decoration: BoxDecoration(
        color: AppSurfaces.cardFill(context, tier: GlassSurfaceTier.overlay),
        border: Border(
          bottom: BorderSide(
            color: AppSurfaces.borderColor(context, tier: GlassSurfaceTier.overlay),
            width: 1,
          ),
        ),
      ),
      child: SafeArea(
        bottom: false,
        child: Container(
          key: const Key('ani_shell_top_bar'),
          height: barHeight,
          padding: EdgeInsets.symmetric(horizontal: isCompact ? 10 : 14),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final narrowBar = constraints.maxWidth < 260;
              final hideBrandForTightWidth =
                  narrowBar && showProfileInTopBar;
              final showLeftArea = !hideBrandForTightWidth;

              return Row(
                children: [
                  // Left: Profile pill on Mobile/Tablet + active section title;
                  // Desktop places profile + animated brand switcher in the left sidebar.
                  if (showLeftArea) ...[
                    Expanded(
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (showProfileInTopBar)
                              Tooltip(
                                message: 'AniTrack',
                                child: InkWell(
                                  key: const Key('shell_topbar_brand_btn'),
                                  onTap: () {
                                    if (currentPath != AppRoutes.discover) {
                                      context.go(AppRoutes.discover);
                                    }
                                  },
                                  borderRadius: BorderRadius.circular(10),
                                  child: const SizedBox(
                                    width: 34,
                                    height: 34,
                                    child: Center(
                                      child: AniBrandMark(
                                        key: Key('shell_topbar_brand_icon'),
                                        iconSize: 26,
                                        padding: 0,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            if (showProfileInTopBar &&
                                screen.width >= 560 &&
                                constraints.maxWidth >= 360 &&
                                contextLabel.isNotEmpty) ...[
                              const SizedBox(width: 10),
                              Container(
                                width: 1,
                                height: 15,
                                color: cs.outlineVariant.withValues(alpha: 0.3),
                              ),
                              const SizedBox(width: 10),
                            ],
                            if ((!showProfileInTopBar ||
                                    (screen.width >= 560 &&
                                        constraints.maxWidth >= 360)) &&
                                contextLabel.isNotEmpty)
                              Flexible(
                                child: Text(
                                  contextLabel,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 13.5,
                                    color: showProfileInTopBar
                                        ? cs.onSurfaceVariant
                                        : cs.onSurface,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                    SizedBox(width: narrowBar ? 4 : 8),
                  ] else
                    const Spacer(),

                  // Right cluster scales cleanly if transient resize constraints are narrow.
                  Flexible(
                    flex: 0,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerRight,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          // Contextual per-screen actions placed immediately left of the persistent utility trio
                          ...contextActions,
                          if (contextActions.isNotEmpty)
                            Container(
                              margin: const EdgeInsets.symmetric(horizontal: 4),
                              width: 1,
                              height: 15,
                              color: cs.outlineVariant.withValues(alpha: 0.28),
                            ),

                          // Persistent Right Bar: Search -> Bell -> Settings (uniform 34x34 centered icons)
                          IconButton(
                            key: const Key('shell_topbar_search_btn'),
                            tooltip: context.l10n.navSearch,
                            style: _compactIconStyle,
                            alignment: Alignment.center,
                            icon: Icon(
                              Symbols.search,
                              size: 21,
                              weight: 600,
                              fill: isOnSearch ? 1 : 0,
                              color: isOnSearch ? cs.primary : cs.onSurface,
                            ),
                            onPressed: () {
                              AnimeSearchCommandPalette.show(context);
                            },
                          ),
                          if (notificationsEnabled) ...[
                            const SizedBox(width: 4),
                            const Padding(
                              key: Key('shell_topbar_bell_slot'),
                              padding: EdgeInsets.zero,
                              child: NotificationInboxBellButton(
                                size: 21,
                                weight: 600,
                                buttonExtent: 34,
                              ),
                            ),
                          ],
                          const SizedBox(width: 4),
                          IconButton(
                            key: const Key('shell_topbar_settings_btn'),
                            tooltip: context.l10n.navSettings,
                            style: _compactIconStyle,
                            alignment: Alignment.center,
                            icon: Icon(
                              Symbols.settings,
                              size: 21,
                              weight: 600,
                              fill: isOnSettings ? 1 : 0,
                              color: isOnSettings ? cs.primary : cs.onSurface,
                            ),
                            onPressed: () {
                              if (!isOnSettings) {
                                context.push(AppRoutes.profile);
                              }
                            },
                          ),
                          if (showProfileInTopBar) ...[
                            const SizedBox(width: 4),
                            ShellAccountMenuButton(
                              key: const Key('shell_topbar_profile_menu'),
                              menuOffset: const Offset(0, 38),
                              customChild: SizedBox(
                                key: const Key('shell_topbar_avatar_btn'),
                                width: 34,
                                height: 34,
                                child: Center(
                                  child: UserAvatarBadge(
                                    avatarUrl: userAvatarUrl,
                                    username: username ?? 'Guest',
                                    size: 28,
                                    isGuest: !isAuthenticated,
                                    borderColor: isAuthenticated
                                        ? cs.primary.withValues(alpha: 0.65)
                                        : null,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );

    if (blurSigma > 0) {
      barBody = ClipRect(
        child: AppSurfaces.buildBackdropFilter(
          context,
          enabled: true,
          sigma: blurSigma,
          child: barBody,
        ),
      );
    }

    return RepaintBoundary(child: barBody);
  }
}
