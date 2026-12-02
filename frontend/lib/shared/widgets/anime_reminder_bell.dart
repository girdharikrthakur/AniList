import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/providers/feature_flags_provider.dart';
import 'package:anitrack/core/providers/notifications_provider.dart';
import 'package:anitrack/core/providers/user_preferences_provider.dart';
import 'package:anitrack/core/services/platform_notification_service.dart';
import 'package:anitrack/shared/design_system/in_app_notification.dart';
import 'package:anitrack/shared/widgets/notifications_inbox_sheet.dart';

/// Header/AppBar notification bell icon button with live unread counter pill.
class NotificationInboxBellButton extends ConsumerWidget {
  final double size;

  const NotificationInboxBellButton({super.key, this.size = 21});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final enabled = ref.watch(
      featureFlagsProvider.select((f) => f.isNotificationsEnabled),
    );
    if (!enabled) return const SizedBox.shrink();

    final unreadCount = ref.watch(
      notificationsProvider.select((s) => s.unreadCount),
    );
    final cs = Theme.of(context).colorScheme;

    return Tooltip(
      message: 'Notifications',
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          IconButton(
            icon: Icon(
              unreadCount > 0
                  ? Symbols.notifications_active
                  : Symbols.notifications,
              size: size,
              fill: unreadCount > 0 ? 1 : 0,
              color: unreadCount > 0 ? cs.primary : cs.onSurface,
            ),
            onPressed: () => NotificationsInboxSheet.show(context),
          ),
          if (unreadCount > 0)
            Positioned(
              right: 6,
              top: 6,
              child: IgnorePointer(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 5,
                    vertical: 1,
                  ),
                  decoration: BoxDecoration(
                    color: cs.primary,
                    borderRadius: BorderRadius.circular(99),
                    border: Border.all(
                      color: cs.surface,
                      width: 1.5,
                    ),
                  ),
                  child: Text(
                    unreadCount > 99 ? '99+' : '$unreadCount',
                    style: TextStyle(
                      color: cs.onPrimary,
                      fontSize: 9.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Reusable per-anime notification bell toggle for Airing Schedule cards,
/// Anime Cards, Watchlist rows, Quick Peek, and Anime Detail screens.
class AnimeReminderBellButton extends ConsumerWidget {
  final int animeId;
  final String animeTitle;
  final int? episode;
  final DateTime? airingAt;
  final String? route;
  final bool compact;
  final bool circularAppBar;
  final bool scheduleContext;
  final String? label;

  const AnimeReminderBellButton({
    super.key,
    required this.animeId,
    required this.animeTitle,
    this.episode,
    this.airingAt,
    this.route,
    this.compact = false,
    this.circularAppBar = false,
    this.scheduleContext = false,
    this.label,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final flags = ref.watch(featureFlagsProvider);
    final allowed = flags.isNotificationsEnabled &&
        (scheduleContext
            ? flags.isScheduleNotificationsEnabled
            : flags.isNotificationCardBellEnabled);
    if (!allowed) return const SizedBox.shrink();

    final isSubscribed = ref.watch(
      animeNotificationSubsProvider.select((s) => s.isSubscribed(animeId)),
    );
    final cs = Theme.of(context).colorScheme;
    final tooltipText = isSubscribed
        ? 'Cancel alert for $animeTitle'
        : 'Notify me when episodes air';

    Future<void> handleToggle() async {
      final nowSub = await ref
          .read(animeNotificationSubsProvider.notifier)
          .toggleSubscription(
            animeId: animeId,
            animeTitle: animeTitle,
            episode: episode,
            airingAt: airingAt,
            route: route,
          );
      if (!context.mounted) return;
      if (nowSub) {
        final prefs = ref.read(userPreferencesProvider);
        if (flags.isOsNotificationsEnabled && prefs.notifyOsPopups) {
          final status = await ref
              .read(platformNotificationServiceProvider)
              .checkPermissionStatus();
          if (!context.mounted) return;
          if (status == NotificationPermissionState.denied) {
            InAppNotification.warning(
              context,
              'In-app alert saved for $animeTitle. Allow notifications in system settings for OS popups.',
            );
            return;
          }
        }
        InAppNotification.success(
          context,
          'Episode alerts enabled for $animeTitle',
        );
      } else {
        InAppNotification.info(
          context,
          'Episode alerts disabled for $animeTitle',
        );
      }
    }

    if (circularAppBar) {
      return Container(
        decoration: BoxDecoration(
          color: cs.surface.withValues(alpha: 0.88),
          shape: BoxShape.circle,
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.15),
            width: 0.8,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.15),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: IconButton(
          icon: Icon(
            isSubscribed
                ? Symbols.notifications_active
                : Symbols.notifications,
            color: isSubscribed ? cs.primary : cs.onSurface,
            size: 20,
            fill: isSubscribed ? 1 : 0,
          ),
          tooltip: tooltipText,
          onPressed: handleToggle,
        ),
      );
    }

    if (compact) {
      return Tooltip(
        message: tooltipText,
        child: Material(
          color: isSubscribed
              ? cs.primary.withValues(alpha: 0.92)
              : Colors.black.withValues(alpha: 0.65),
          borderRadius: BorderRadius.circular(20),
          child: InkWell(
            onTap: handleToggle,
            borderRadius: BorderRadius.circular(20),
            child: Padding(
              padding: const EdgeInsets.all(6),
              child: Icon(
                isSubscribed
                    ? Symbols.notifications_active
                    : Symbols.notifications,
                size: 14,
                fill: isSubscribed ? 1 : 0,
                color: isSubscribed ? cs.onPrimary : Colors.white,
              ),
            ),
          ),
        ),
      );
    }

    return Tooltip(
      message: tooltipText,
      child: Material(
        color: isSubscribed
            ? cs.primary.withValues(alpha: 0.16)
            : cs.surfaceContainerHighest.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          onTap: handleToggle,
          borderRadius: BorderRadius.circular(10),
          child: Container(
            padding: EdgeInsets.symmetric(
              horizontal: label != null ? 10 : 8,
              vertical: 6,
            ),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: isSubscribed
                    ? cs.primary.withValues(alpha: 0.55)
                    : cs.outlineVariant.withValues(alpha: 0.45),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  isSubscribed
                      ? Symbols.notifications_active
                      : Symbols.notifications,
                  size: 15,
                  fill: isSubscribed ? 1 : 0,
                  color: isSubscribed ? cs.primary : cs.onSurfaceVariant,
                ),
                if (label != null) ...[
                  const SizedBox(width: 5),
                  Text(
                    isSubscribed ? 'Notifying' : label!,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: isSubscribed ? cs.primary : cs.onSurfaceVariant,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
