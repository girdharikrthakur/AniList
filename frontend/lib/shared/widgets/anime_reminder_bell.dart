import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/providers/feature_flags_provider.dart';
import 'package:anitrack/core/providers/notifications_provider.dart';
import 'package:anitrack/core/providers/user_preferences_provider.dart';
import 'package:anitrack/core/services/platform_notification_service.dart';
import 'package:anitrack/core/theme/app_theme.dart';
import 'package:anitrack/shared/design_system/in_app_notification.dart';
import 'package:anitrack/shared/widgets/glass_container.dart';
import 'package:anitrack/shared/widgets/notifications_inbox_sheet.dart';

/// Header/AppBar notification bell icon button with live unread counter pill.
class NotificationInboxBellButton extends ConsumerWidget {
  final double size;
  final double? buttonExtent;
  final double? weight;

  const NotificationInboxBellButton({
    super.key,
    this.size = 21,
    this.buttonExtent,
    this.weight,
  });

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
    final extent = buttonExtent;
    final isCompact = extent != null && extent <= 36;

    final button = SizedBox(
      width: extent,
      height: extent,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: [
          IconButton(
            tooltip: unreadCount > 0
                ? 'Notifications ($unreadCount unread)'
                : 'Notifications',
            constraints: extent != null
                ? BoxConstraints.tightFor(width: extent, height: extent)
                : null,
            padding: extent != null ? EdgeInsets.zero : null,
            alignment: Alignment.center,
            style: extent != null
                ? IconButton.styleFrom(
                    fixedSize: Size.square(extent),
                    minimumSize: Size.square(extent),
                    maximumSize: Size.square(extent),
                    padding: EdgeInsets.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  )
                : null,
            icon: Icon(
              unreadCount > 0
                  ? Symbols.notifications_active
                  : Symbols.notifications,
              size: size,
              weight: weight,
              fill: unreadCount > 0 ? 1 : 0,
              color: unreadCount > 0 ? cs.primary : cs.onSurface,
            ),
            onPressed: () => NotificationsInboxSheet.show(context),
          ),
          if (unreadCount > 0)
            Positioned(
              right: isCompact ? -1 : 5,
              top: isCompact ? 1 : 5,
              child: IgnorePointer(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 0.5,
                  ),
                  decoration: BoxDecoration(
                    color: cs.primary,
                    borderRadius: AniSurfaceStyle.badgeBorderRadiusOf(context),
                    border: Border.all(
                      color: cs.surface,
                      width: 1.5,
                    ),
                  ),
                  child: Text(
                    unreadCount > 99 ? '99+' : '$unreadCount',
                    style: TextStyle(
                      color: cs.onPrimary,
                      fontSize: 9,
                      height: 1.1,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );

    return Tooltip(
      message: 'Notifications',
      child: button,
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
  final bool expandWidth;
  final double? height;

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
    this.expandWidth = false,
    this.height,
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
          boxShadow: AppShadows.customGlow(
            context,
            color: Colors.black,
            alpha: 0.15,
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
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
        borderRadius: AniSurfaceStyle.buttonRadiusOf(context, compact: true) >= 900.0
            ? BorderRadius.circular(999)
            : BorderRadius.circular(
                AniSurfaceStyle.buttonRadiusOf(context, compact: true),
              ),
        child: InkWell(
          onTap: handleToggle,
          borderRadius: AniSurfaceStyle.buttonRadiusOf(context, compact: true) >= 900.0
              ? BorderRadius.circular(999)
              : BorderRadius.circular(
                  AniSurfaceStyle.buttonRadiusOf(context, compact: true),
                ),
          child: Container(
            height: height,
            width: expandWidth ? double.infinity : null,
            alignment: expandWidth || height != null ? Alignment.center : null,
            padding: EdgeInsets.symmetric(
              horizontal: label != null ? 12 : 8,
              vertical: height != null ? 0 : 6,
            ),
            decoration: BoxDecoration(
              borderRadius: AniSurfaceStyle.buttonRadiusOf(context, compact: true) >= 900.0
                  ? BorderRadius.circular(999)
                  : BorderRadius.circular(
                      AniSurfaceStyle.buttonRadiusOf(context, compact: true),
                    ),
              border: Border.all(
                color: isSubscribed
                    ? cs.primary.withValues(alpha: 0.65)
                    : cs.outlineVariant.withValues(alpha: 0.55),
              ),
            ),
            child: Row(
              mainAxisSize: expandWidth ? MainAxisSize.max : MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  isSubscribed
                      ? Symbols.notifications_active
                      : Symbols.notifications,
                  size: 16,
                  fill: isSubscribed ? 1 : 0,
                  color: isSubscribed ? cs.primary : cs.onSurfaceVariant,
                ),
                if (label != null) ...[
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      isSubscribed ? 'Notifying' : label!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: isSubscribed ? cs.primary : cs.onSurface,
                      ),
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
