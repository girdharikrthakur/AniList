import 'dart:ui';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/providers/feature_flags_provider.dart';
import 'package:anitrack/core/providers/notifications_provider.dart';
import 'package:anitrack/core/router/routes.dart';
import 'package:anitrack/core/theme/app_theme.dart';
import 'package:anitrack/core/theme/app_transitions.dart';
import 'package:anitrack/shared/design_system/in_app_notification.dart';
import 'package:anitrack/shared/widgets/glass_container.dart';

/// Frosted cross-platform Notification Inbox displaying watchlist episode alerts,
/// interest-based anime picks, editorial news updates, and schedule reminders.
class NotificationsInboxSheet extends ConsumerStatefulWidget {
  const NotificationsInboxSheet({super.key});

  static Future<void> show(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final glassEnabled = AniSurfaceStyle.isGlassEnabled(context);
    if (size.width >= 680) {
      return showAniDialog(
        context: context,
        barrierColor: Colors.black.withValues(alpha: 0.44),
        blurSigma: glassEnabled ? 10.0 : 0.0,
        builder: (dialogCtx) {
          final s = MediaQuery.sizeOf(dialogCtx);
          return Dialog(
            backgroundColor: Colors.transparent,
            elevation: 0,
            insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: (s.width * 0.56).clamp(560.0, 700.0),
                maxHeight: (s.height * 0.84).clamp(540.0, 780.0),
              ),
              child: const NotificationsInboxSheet(),
            ),
          );
        },
      );
    }
    return showAniModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      blurSigma: glassEnabled ? 8.0 : 0.0,
      builder: (sheetCtx) {
        final s = MediaQuery.sizeOf(sheetCtx);
        return ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: (s.height * 0.86).clamp(480.0, 760.0),
          ),
          child: const NotificationsInboxSheet(),
        );
      },
    );
  }

  @override
  ConsumerState<NotificationsInboxSheet> createState() =>
      _NotificationsInboxSheetState();
}

class _NotificationsInboxSheetState
    extends ConsumerState<NotificationsInboxSheet> {
  NotificationFilterTab _selectedTab = NotificationFilterTab.all;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        ref.read(notificationsProvider.notifier).syncFromServer(force: true);
      }
    });
  }

  String _relativeTime(DateTime dt) {
    final diff = DateTime.now().difference(dt);
    if (diff.isNegative) {
      final mins = diff.inMinutes.abs();
      if (mins < 60) return 'in ${mins}m';
      final hours = diff.inHours.abs();
      if (hours < 24) return 'in ${hours}h';
      return 'in ${diff.inDays.abs()}d';
    }
    if (diff.inSeconds < 60) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    return '${diff.inDays}d ago';
  }

  (IconData icon, String label, Color color) _metaForType(
    AppNotificationType type,
    ColorScheme cs,
  ) {
    return switch (type) {
      AppNotificationType.airing ||
      AppNotificationType.watchlistAiring => (
          Symbols.live_tv,
          'Watchlist',
          cs.primary,
        ),
      AppNotificationType.episodeReminder => (
          Symbols.notifications_active,
          'Reminder',
          cs.tertiary,
        ),
      AppNotificationType.episodeDrop => (
          Symbols.new_releases,
          'Episode Drop',
          const Color(0xFFF97316),
        ),
      AppNotificationType.interestMatch => (
          Symbols.bolt,
          'For You',
          const Color(0xFF10B981),
        ),
      AppNotificationType.blogNews => (
          Symbols.newspaper,
          'News',
          const Color(0xFF38BDF8),
        ),
      AppNotificationType.verification => (
          Symbols.verified_user,
          'Security',
          const Color(0xFFF59E0B),
        ),
      AppNotificationType.sync => (
          Symbols.sync,
          'Sync',
          cs.secondary,
        ),
      AppNotificationType.system => (
          Symbols.campaign,
          'Update',
          cs.primary,
        ),
    };
  }

  String? _resolveTargetRoute(AppNotification item) {
    final rawRoute = item.route?.trim();
    if (rawRoute != null && rawRoute.isNotEmpty) {
      return rawRoute;
    }
    if (item.animeId != null) {
      return AppRoutes.animeDetailRoute(item.animeId!);
    }
    if (item.postId != null) {
      return AppRoutes.postDetailRoute(item.postId!);
    }
    return null;
  }

  void _openNotification(AppNotification item) {
    ref.read(notificationsProvider.notifier).markRead(item.id);
    final targetRoute = _resolveTargetRoute(item);
    if (targetRoute != null && targetRoute.isNotEmpty) {
      final router = GoRouter.of(context);
      Navigator.of(context).pop();
      router.push(targetRoute);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final flags = ref.watch(featureFlagsProvider);
    final notifState = ref.watch(notificationsProvider);
    final filteredItems = notifState.filtered(_selectedTab);
    final glassEnabled = AniSurfaceStyle.isGlassEnabled(context);

    final allCount = notifState.filtered(NotificationFilterTab.all).length;
    final watchlistCount =
        notifState.filtered(NotificationFilterTab.watchlist).length;
    final episodeDropsCount =
        notifState.filtered(NotificationFilterTab.episodeDrops).length;
    final interestsCount =
        notifState.filtered(NotificationFilterTab.interests).length;
    final newsCount = notifState.filtered(NotificationFilterTab.news).length;

    final sheetBody = Container(
      decoration: AppSurfaces.cardDecoration(
        context,
        radius: 22,
        tier: GlassSurfaceTier.overlay,
      ),
      child: GlassSurfaceScope(
        insideGlassSurface: true,
        child: Material(
          type: MaterialType.transparency,
          child: IconTheme(
            data: IconThemeData(color: cs.onSurface),
            child: Column(
              children: [
                // Frosted Header bar
                Container(
                  padding: const EdgeInsets.fromLTRB(16, 14, 14, 12),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        cs.primary.withValues(alpha: glassEnabled ? 0.08 : 0.04),
                        Colors.transparent,
                      ],
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 34,
                            height: 34,
                            decoration: BoxDecoration(
                              color: cs.primary.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: cs.primary.withValues(alpha: 0.28),
                              ),
                            ),
                            child: Icon(
                              Symbols.notifications_active,
                              size: 17,
                              color: cs.primary,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Text(
                                      'Notifications',
                                      style:
                                          theme.textTheme.titleMedium?.copyWith(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 15.5,
                                        color: cs.onSurface,
                                      ),
                                    ),
                                    if (notifState.unreadCount > 0) ...[
                                      const SizedBox(width: 8),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 7,
                                          vertical: 2,
                                        ),
                                        decoration: BoxDecoration(
                                          color: cs.primary,
                                          borderRadius:
                                              BorderRadius.circular(99),
                                        ),
                                        child: Text(
                                          '${notifState.unreadCount}',
                                          style: TextStyle(
                                            color: cs.onPrimary,
                                            fontSize: 10.5,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                                const SizedBox(height: 1),
                                Text(
                                  'Episode drops, watchlist airings, taste picks & news',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: cs.onSurfaceVariant,
                                    fontSize: 11.5,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          _HeaderIconAction(
                            icon: Symbols.refresh,
                            tooltip: 'Refresh notifications',
                            onPressed: () {
                              ref
                                  .read(notificationsProvider.notifier)
                                  .syncFromServer(force: true);
                              InAppNotification.info(
                                context,
                                'Notifications refreshed',
                              );
                            },
                          ),
                          if (notifState.unreadCount > 0) ...[
                            const SizedBox(width: 6),
                            _HeaderIconAction(
                              icon: Symbols.done_all,
                              tooltip: 'Mark all read',
                              onPressed: () => ref
                                  .read(notificationsProvider.notifier)
                                  .markAllRead(),
                            ),
                          ],
                          if (notifState.items.isNotEmpty) ...[
                            const SizedBox(width: 6),
                            _HeaderIconAction(
                              icon: Symbols.delete_sweep,
                              tooltip: 'Clear notifications',
                              onPressed: () => ref
                                  .read(notificationsProvider.notifier)
                                  .clearAll(),
                            ),
                          ],
                          const SizedBox(width: 6),
                          _HeaderIconAction(
                            icon: Symbols.close,
                            tooltip: 'Close',
                            onPressed: () => Navigator.of(context).pop(),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      // Frosted Filter Pills Strip
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            _FilterChipPill(
                              label: 'All',
                              count: allCount,
                              selected: _selectedTab == NotificationFilterTab.all,
                              onTap: () => setState(
                                () => _selectedTab = NotificationFilterTab.all,
                              ),
                            ),
                            const SizedBox(width: 7),
                            _FilterChipPill(
                              label: 'Watchlist',
                              count: watchlistCount,
                              selected:
                                  _selectedTab == NotificationFilterTab.watchlist,
                              onTap: () => setState(
                                () => _selectedTab =
                                    NotificationFilterTab.watchlist,
                              ),
                            ),
                            const SizedBox(width: 7),
                            _FilterChipPill(
                              label: 'Episode Drops',
                              count: episodeDropsCount,
                              selected: _selectedTab ==
                                  NotificationFilterTab.episodeDrops,
                              onTap: () => setState(
                                () => _selectedTab =
                                    NotificationFilterTab.episodeDrops,
                              ),
                            ),
                            const SizedBox(width: 7),
                            _FilterChipPill(
                              label: 'For You',
                              count: interestsCount,
                              selected:
                                  _selectedTab == NotificationFilterTab.interests,
                              onTap: () => setState(
                                () => _selectedTab =
                                    NotificationFilterTab.interests,
                              ),
                            ),
                            const SizedBox(width: 7),
                            _FilterChipPill(
                              label: 'News',
                              count: newsCount,
                              selected: _selectedTab == NotificationFilterTab.news,
                              onTap: () => setState(
                                () => _selectedTab = NotificationFilterTab.news,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                Divider(
                  height: 1,
                  thickness: 1,
                  color: AppSurfaces.borderColor(
                    context,
                    tier: GlassSurfaceTier.nested,
                  ),
                ),

                // Notification list body
                Expanded(
                  child: !flags.isNotificationsEnabled
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Symbols.notifications_off,
                                  size: 38,
                                  color: cs.onSurfaceVariant,
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  'Notifications are temporarily disabled',
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'An administrator has paused the global notification engine.',
                                  textAlign: TextAlign.center,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: cs.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        )
                      : filteredItems.isEmpty
                          ? Center(
                              child: Padding(
                                padding: const EdgeInsets.all(24),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Symbols.notifications_none,
                                      size: 40,
                                      color: cs.onSurfaceVariant
                                          .withValues(alpha: 0.7),
                                    ),
                                    const SizedBox(height: 10),
                                    Text(
                                      'All caught up',
                                      style: theme.textTheme.titleSmall?.copyWith(
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      'Enable bell alerts on airing cards or watchlists to get episode and news updates.',
                                      textAlign: TextAlign.center,
                                      style: theme.textTheme.bodySmall?.copyWith(
                                        color: cs.onSurfaceVariant,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            )
                          : ListView.separated(
                              padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                              itemCount: filteredItems.length,
                              separatorBuilder: (_, _) =>
                                  const SizedBox(height: 7),
                              itemBuilder: (context, index) {
                                final item = filteredItems[index];
                                final (icon, label, accent) =
                                    _metaForType(item.type, cs);
                                final hasTarget =
                                    _resolveTargetRoute(item) != null;

                                return _NotificationCard(
                                  item: item,
                                  icon: icon,
                                  label: label,
                                  accent: accent,
                                  timeLabel: _relativeTime(item.createdAt),
                                  canNavigate: hasTarget,
                                  onTap: () => _openNotification(item),
                                  onDismiss: () => ref
                                      .read(notificationsProvider.notifier)
                                      .dismiss(item.id),
                                );
                              },
                            ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    return ClipRRect(
      borderRadius: BorderRadius.circular(22),
      child: glassEnabled
          ? BackdropFilter(
              filter: ImageFilter.blur(
                sigmaX: AppSurfaces.overlayBlurSigma,
                sigmaY: AppSurfaces.overlayBlurSigma,
              ),
              child: sheetBody,
            )
          : sheetBody,
    );
  }
}

class _NotificationCard extends StatefulWidget {
  final AppNotification item;
  final IconData icon;
  final String label;
  final Color accent;
  final String timeLabel;
  final bool canNavigate;
  final VoidCallback onTap;
  final VoidCallback onDismiss;

  const _NotificationCard({
    required this.item,
    required this.icon,
    required this.label,
    required this.accent,
    required this.timeLabel,
    required this.canNavigate,
    required this.onTap,
    required this.onDismiss,
  });

  @override
  State<_NotificationCard> createState() => _NotificationCardState();
}

class _NotificationCardState extends State<_NotificationCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final item = widget.item;
    final hasImage = item.imageUrl != null && item.imageUrl!.trim().isNotEmpty;

    final baseFill = item.isRead
        ? AppSurfaces.panelFill(context)
        : widget.accent.withValues(alpha: isDark ? 0.12 : 0.08);
    final hoverFill = item.isRead
        ? cs.surfaceContainerHighest.withValues(alpha: isDark ? 0.34 : 0.56)
        : widget.accent.withValues(alpha: isDark ? 0.19 : 0.14);

    final borderColor = !item.isRead
        ? widget.accent.withValues(alpha: _hovered ? 0.55 : 0.34)
        : AppSurfaces.borderColor(
            context,
            hovered: _hovered,
            tier: GlassSurfaceTier.nested,
          );

    return MouseRegion(
      cursor: widget.canNavigate
          ? SystemMouseCursors.click
          : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(13),
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: AppMotion.selectionDuration,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: _hovered ? hoverFill : baseFill,
              borderRadius: BorderRadius.circular(13),
              border: Border.all(color: borderColor, width: 1),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                if (hasImage)
                  Container(
                    width: 42,
                    height: 58,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(9),
                      border: Border.all(
                        color: (!item.isRead
                                ? widget.accent
                                : cs.outlineVariant)
                            .withValues(alpha: 0.36),
                      ),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: CachedNetworkImage(
                      imageUrl: item.imageUrl!,
                      width: 42,
                      height: 58,
                      memCacheWidth: 126,
                      memCacheHeight: 174,
                      fit: BoxFit.cover,
                      placeholder: (_, _) => _CategoryIconBox(
                        icon: widget.icon,
                        color: widget.accent,
                      ),
                      errorWidget: (_, _, _) => _CategoryIconBox(
                        icon: widget.icon,
                        color: widget.accent,
                      ),
                    ),
                  )
                else
                  _CategoryIconBox(
                    icon: widget.icon,
                    color: widget.accent,
                  ),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: widget.accent.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(
                                color: widget.accent.withValues(alpha: 0.22),
                              ),
                            ),
                            child: Text(
                              widget.label,
                              style: TextStyle(
                                fontSize: 9.5,
                                fontWeight: FontWeight.w700,
                                color: widget.accent,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            widget.timeLabel,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: cs.onSurfaceVariant,
                              fontSize: 10.5,
                            ),
                          ),
                          const Spacer(),
                          if (!item.isRead)
                            Container(
                              width: 7,
                              height: 7,
                              margin: const EdgeInsets.only(right: 6),
                              decoration: BoxDecoration(
                                color: widget.accent,
                                shape: BoxShape.circle,
                              ),
                            ),
                          if (widget.canNavigate)
                            Padding(
                              padding: const EdgeInsets.only(right: 4),
                              child: Icon(
                                Symbols.arrow_outward,
                                size: 13,
                                color: _hovered
                                    ? cs.primary
                                    : cs.onSurfaceVariant.withValues(alpha: 0.65),
                              ),
                            ),
                          Tooltip(
                            message: 'Dismiss',
                            child: InkWell(
                              borderRadius: BorderRadius.circular(6),
                              onTap: widget.onDismiss,
                              child: SizedBox(
                                width: 22,
                                height: 22,
                                child: Icon(
                                  Symbols.close,
                                  size: 14,
                                  color: cs.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        item.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                          height: 1.2,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        item.body,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: cs.onSurfaceVariant,
                          fontSize: 11.5,
                          height: 1.25,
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

class _HeaderIconAction extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;

  const _HeaderIconAction({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return Tooltip(
      message: tooltip,
      child: Material(
        color: AppSurfaces.panelFill(context),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(9),
          side: BorderSide(
            color: AppSurfaces.borderColor(
              context,
              tier: GlassSurfaceTier.nested,
            ),
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed,
          hoverColor: cs.primary.withValues(alpha: 0.14),
          child: SizedBox(
            width: 30,
            height: 30,
            child: Center(
              child: Icon(
                icon,
                size: 16,
                color: cs.onSurface,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CategoryIconBox extends StatelessWidget {
  final IconData icon;
  final Color color;

  const _CategoryIconBox({required this.icon, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 42,
      height: 58,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.13),
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: color.withValues(alpha: 0.28)),
      ),
      child: Icon(icon, size: 19, color: color),
    );
  }
}

class _FilterChipPill extends StatelessWidget {
  final String label;
  final int count;
  final bool selected;
  final VoidCallback onTap;

  const _FilterChipPill({
    required this.label,
    required this.count,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(99),
        child: AnimatedContainer(
          duration: AppMotion.tabDuration,
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
          decoration: BoxDecoration(
            color: selected ? cs.primary : AppSurfaces.panelFill(context),
            borderRadius: BorderRadius.circular(99),
            border: Border.all(
              color: selected
                  ? cs.primary
                  : AppSurfaces.borderColor(
                      context,
                      tier: GlassSurfaceTier.nested,
                    ),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: selected ? cs.onPrimary : cs.onSurfaceVariant,
                ),
              ),
              if (count > 0) ...[
                const SizedBox(width: 5),
                Text(
                  '$count',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    color: selected
                        ? cs.onPrimary.withValues(alpha: 0.85)
                        : cs.onSurfaceVariant.withValues(alpha: 0.7),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
