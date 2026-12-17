import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:anitrack/core/router/routes.dart';

/// Active tab index inside [CommunityHubScreen]: `0` = Feed (News), `1` = Social.
final communityActiveTabProvider = StateProvider<int>((ref) => 0);

/// Toggles the inline filter bar inside [WatchlistScreen] from the persistent top bar.
final watchlistInlineSearchVisibleProvider = StateProvider<bool>((ref) => false);

/// Remembers the most recent non-settings route so closing Settings returns
/// cleanly to the previous page instead of hardcoding Discover or exiting the app.
final lastNonSettingsRouteProvider = StateProvider<String>(
  (ref) => AppRoutes.discover,
);

/// Navigates back cleanly from any Settings page to the previous route/tab.
void navigateBackFromSettings(BuildContext context, WidgetRef ref) {
  final router = GoRouter.maybeOf(context);
  if (router != null && router.canPop()) {
    router.pop();
    return;
  }
  final nav = Navigator.maybeOf(context);
  if (nav != null && nav.canPop()) {
    nav.pop();
    return;
  }
  final fallback = ref.read(lastNonSettingsRouteProvider);
  final safeTarget = (fallback == AppRoutes.profile ||
          fallback.startsWith('/settings'))
      ? AppRoutes.discover
      : fallback;
  router?.go(safeTarget);
}
