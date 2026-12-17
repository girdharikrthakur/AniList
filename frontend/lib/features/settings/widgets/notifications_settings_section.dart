import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/providers/feature_flags_provider.dart';
import 'package:anitrack/core/providers/notifications_provider.dart';
import 'package:anitrack/core/providers/user_preferences_provider.dart';
import 'package:anitrack/core/services/platform_notification_service.dart';
import 'package:anitrack/features/settings/utils/setting_availability.dart';
import 'package:anitrack/shared/design_system/design_system.dart';
import 'package:anitrack/shared/widgets/notifications_inbox_sheet.dart';

class NotificationsSettingsSection extends ConsumerStatefulWidget {
  const NotificationsSettingsSection({super.key});

  @override
  ConsumerState<NotificationsSettingsSection> createState() =>
      _NotificationsSettingsSectionState();
}

class _NotificationsSettingsSectionState
    extends ConsumerState<NotificationsSettingsSection> {
  AppLifecycleListener? _lifecycleListener;

  @override
  void initState() {
    super.initState();
    _lifecycleListener = AppLifecycleListener(
      onResume: () {
        if (mounted) {
          ref.invalidate(notificationPermissionStatusProvider);
        }
      },
    );
  }

  @override
  void dispose() {
    _lifecycleListener?.dispose();
    super.dispose();
  }

  String _platformDisplayName(String platformKey) => switch (platformKey) {
        'android' => 'Android',
        'ios' => 'iOS',
        'macos' => 'macOS',
        'windows' => 'Windows',
        'linux' => 'Linux',
        'web' => 'this browser',
        _ => platformKey,
      };

  Widget _buildCard(BuildContext context, {required List<Widget> children}) {
    return Container(
      decoration: AppSurfaces.cardDecoration(context),
      child: Material(
        type: MaterialType.transparency,
        child: Column(children: children),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final flags = ref.watch(featureFlagsProvider);
    final prefs = ref.watch(userPreferencesProvider);
    final subsState = ref.watch(animeNotificationSubsProvider);
    final notifState = ref.watch(notificationsProvider);
    final notifSvc = ref.watch(platformNotificationServiceProvider);
    final permissionStatus =
        ref.watch(notificationPermissionStatusProvider).valueOrNull ??
            NotificationPermissionState.unknown;
    final platformName = _platformDisplayName(notifSvc.platformKey);
    final supportsOsAlerts = SettingAvailability.supportsOsNativeNotifications();
    final canEditLeadTime =
        flags.isNotificationsEnabled && notifSvc.supportsBackgroundScheduledReminders;
    final isPermissionDenied =
        supportsOsAlerts && permissionStatus == NotificationPermissionState.denied;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!flags.isNotificationsEnabled)
          Container(
            margin: const EdgeInsets.only(bottom: 14),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: cs.errorContainer.withValues(alpha: 0.35),
              borderRadius: AniSurfaceStyle.panelBorderRadiusOf(context),
              border: Border.all(color: cs.error.withValues(alpha: 0.45)),
            ),
            child: Row(
              children: [
                Icon(Symbols.notifications_off, size: 20, color: cs.error),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Notifications are currently paused globally by an administrator.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: cs.onSurface,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),

        if (isPermissionDenied && flags.isOsNotificationsEnabled)
          Container(
            margin: const EdgeInsets.only(bottom: 14),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: cs.tertiaryContainer.withValues(alpha: 0.35),
              borderRadius: AniSurfaceStyle.panelBorderRadiusOf(context),
              border: Border.all(color: cs.tertiary.withValues(alpha: 0.45)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Symbols.notifications_paused, size: 20, color: cs.tertiary),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'OS notification permission is turned off on $platformName',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: cs.onSurface,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        'In-app inbox alerts still work, but $platformName cannot show lock-screen or episode reminder popups until notifications are allowed in system settings.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          AniButton.outline(
                            size: AniButtonSize.small,
                            icon: Symbols.security,
                            label: 'Request Notification Access',
                            onPressed: () async {
                              final granted = await notifSvc.requestPermission();
                              ref.invalidate(notificationPermissionStatusProvider);
                              if (!context.mounted) return;
                              if (granted) {
                                InAppNotification.success(
                                  context,
                                  'Notifications enabled on $platformName.',
                                );
                              } else {
                                InAppNotification.warning(
                                  context,
                                  'Permission denied. Enable notifications for AniTrack in $platformName system settings.',
                                );
                              }
                            },
                          ),
                          if (notifSvc.canOpenNotificationSettings)
                            AniButton.ghost(
                              size: AniButtonSize.small,
                              icon: Symbols.settings,
                              label: 'Open System Settings',
                              onPressed: () async {
                                final opened =
                                    await notifSvc.openNotificationSettings();
                                if (!opened && context.mounted) {
                                  InAppNotification.warning(
                                    context,
                                    'Could not open $platformName settings automatically.',
                                  );
                                }
                              },
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

        _buildCard(
          context,
          children: [
            SwitchListTile(
              secondary: const Icon(Symbols.live_tv),
              title: const Text('Watchlist Episode & Premiere Alerts'),
              subtitle: Text(
                flags.isWatchlistNotificationsEnabled
                    ? 'Notify when shows in your Watching or Plan to Watch list air'
                    : 'Paused by admin policy',
              ),
              value: prefs.notifyWatchlistEpisodes,
              onChanged: flags.isWatchlistNotificationsEnabled
                  ? (val) => ref
                      .read(userPreferencesProvider.notifier)
                      .setNotifyWatchlistEpisodes(val)
                  : null,
            ),
            const Divider(height: 1, thickness: 0.5),
            SwitchListTile(
              secondary: const Icon(Symbols.bolt),
              title: const Text('Interest & Taste Recommendations'),
              subtitle: Text(
                flags.isInterestNotificationsEnabled
                    ? 'Notify about high-affinity airing and seasonal matches for your taste profile'
                    : 'Paused by admin policy',
              ),
              value: prefs.notifyInterests,
              onChanged: flags.isInterestNotificationsEnabled
                  ? (val) => ref
                      .read(userPreferencesProvider.notifier)
                      .setNotifyInterests(val)
                  : null,
            ),
            const Divider(height: 1, thickness: 0.5),
            SwitchListTile(
              secondary: const Icon(Symbols.newspaper),
              title: const Text('Official News & Editorial Blog Alerts'),
              subtitle: Text(
                flags.isPostNotificationsEnabled
                    ? 'Receive alerts when editorial announcements or featured blog posts go live'
                    : 'Paused by admin policy',
              ),
              value: prefs.notifyBlogNews,
              onChanged: flags.isPostNotificationsEnabled
                  ? (val) => ref
                      .read(userPreferencesProvider.notifier)
                      .setNotifyBlogNews(val)
                  : null,
            ),
            const Divider(height: 1, thickness: 0.5),
            SwitchListTile(
              secondary: const Icon(Symbols.notifications_active),
              title: const Text('OS Native Alerts'),
              subtitle: Text(
                !flags.isOsNotificationsEnabled
                    ? 'Paused by admin policy'
                    : !supportsOsAlerts
                        ? 'Unavailable in Web browsers — in-app bell alerts remain active'
                        : isPermissionDenied
                            ? 'Blocked in $platformName system settings (tap Request Notification Access above)'
                            : notifSvc.supportsBackgroundScheduledReminders
                                ? 'Deliver native alerts and scheduled reminders on $platformName'
                                : 'Deliver alerts while AniTrack is open on $platformName (background scheduling is unsupported here)',
              ),
              value: supportsOsAlerts && prefs.notifyOsPopups && !isPermissionDenied,
              onChanged: supportsOsAlerts && flags.isOsNotificationsEnabled
                  ? (val) async {
                      if (val) {
                        final granted = await notifSvc.requestPermission();
                        ref.invalidate(notificationPermissionStatusProvider);
                        if (!granted && context.mounted) {
                          InAppNotification.warning(
                            context,
                            'Notification permission was not granted on $platformName.',
                          );
                        }
                        ref
                            .read(userPreferencesProvider.notifier)
                            .setNotifyOsPopups(granted);
                      } else {
                        ref
                            .read(userPreferencesProvider.notifier)
                            .setNotifyOsPopups(false);
                      }
                    }
                  : null,
            ),
          ],
        ),

        const SizedBox(height: 14),

        _buildCard(
          context,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(
                children: [
                  const Icon(Symbols.timer, size: 22),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Episode Reminder Lead Time',
                          style: theme.textTheme.bodyLarge,
                        ),
                        Text(
                          !flags.isNotificationsEnabled
                              ? 'Paused by admin policy'
                              : !notifSvc.supportsBackgroundScheduledReminders
                                  ? 'Background scheduled reminders require mobile or Windows/macOS desktop'
                                  : 'How early to fire scheduled alerts before simulcast airtime',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  AniDropdown<int>(
                    value: const {0, 5, 15, 30, 60}
                            .contains(prefs.notifyLeadMinutes)
                        ? prefs.notifyLeadMinutes
                        : 15,
                    width: 155,
                    enabled: canEditLeadTime,
                    items: const [
                      AniDropdownItem(
                        value: 0,
                        label: 'At broadcast',
                        sublabel: 'Notify right as episode airs',
                      ),
                      AniDropdownItem(
                        value: 5,
                        label: '5 min before',
                        sublabel: 'Short pre-airing heads-up',
                      ),
                      AniDropdownItem(
                        value: 15,
                        label: '15 min before',
                        sublabel: 'Recommended default window',
                      ),
                      AniDropdownItem(
                        value: 30,
                        label: '30 min before',
                        sublabel: 'Early episode reminder',
                      ),
                      AniDropdownItem(
                        value: 60,
                        label: '1 hour before',
                        sublabel: 'Advance schedule reminder',
                      ),
                    ],
                    onChanged: (mins) => ref
                        .read(userPreferencesProvider.notifier)
                        .setNotifyLeadMinutes(mins),
                  ),
                ],
              ),
            ),
          ],
        ),

        const SizedBox(height: 14),

        _buildCard(
          context,
          children: [
            Padding(
              padding: const EdgeInsets.all(14),
              child: Wrap(
                spacing: 10,
                runSpacing: 10,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  AniButton.primary(
                    size: AniButtonSize.small,
                    icon: Symbols.notifications_active,
                    label: 'Open Inbox (${notifState.unreadCount})',
                    onPressed: () => NotificationsInboxSheet.show(context),
                  ),
                  if (supportsOsAlerts)
                    AniButton.outline(
                      size: AniButtonSize.small,
                      icon: Symbols.send,
                      label: 'Send Test OS Alert',
                      onPressed: (flags.isOsNotificationsEnabled && !isPermissionDenied)
                        ? () async {
                            final granted = await notifSvc.requestPermission();
                            ref.invalidate(notificationPermissionStatusProvider);
                            if (!granted) {
                              if (context.mounted) {
                                InAppNotification.warning(
                                  context,
                                  'Allow notifications in $platformName settings to send a test alert.',
                                );
                              }
                              return;
                            }
                            await notifSvc.showInstant(
                              id: 900001,
                              title: 'AniTrack Alert Active',
                              body:
                                  'Native notifications are configured on $platformName.',
                            );
                            if (context.mounted) {
                              InAppNotification.success(
                                context,
                                'Dispatched test alert on $platformName',
                              );
                            }
                          }
                        : null,
                  ),
                  Text(
                    'Active anime bell alerts: ${subsState.subscriptions.length}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: cs.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }
}
