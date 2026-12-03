import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/constants/app_constants.dart';
import 'package:anitrack/core/l10n/app_locale.dart';
import 'package:anitrack/core/providers/user_preferences_provider.dart';
import 'package:anitrack/features/auth/providers/auth_state_provider.dart';
import 'package:anitrack/features/scrobble/providers/scrobble_provider.dart';
import 'package:anitrack/features/scrobble/widgets/scrobble_activity_sheet.dart';
import 'package:anitrack/shared/design_system/design_system.dart';

class PlaybackSettingsSection extends ConsumerWidget {
  const PlaybackSettingsSection({super.key});

  Widget _buildCard(BuildContext context, {required List<Widget> children}) {
    return Container(
      decoration: AppSurfaces.cardDecoration(context),
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          children: children,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final prefs = ref.watch(userPreferencesProvider);
    final preferredStreaming = prefs.preferredStreaming;
    final autoPlayTrailers = prefs.autoPlayTrailers;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildCard(
          context,
          children: [
            _PlaybackPlatformRow(
              title: l10n.playbackPreferredProvider,
              subtitle: preferredStreaming,
              selectedValue: preferredStreaming,
              items: ['Crunchyroll', 'Netflix', 'HIDIVE', 'Hulu', 'YouTube']
                  .map(
                    (site) => AniDropdownItem<String>(
                      value: site,
                      label: site,
                      sublabel: l10n.playbackDefaultOn(site),
                      icon: Symbols.play_circle,
                    ),
                  )
                  .toList(),
              onChanged: (selected) {
                ref.read(userPreferencesProvider.notifier).setPreferredStreaming(selected);
              },
            ),
            const Divider(height: 1, thickness: 0.5),
            SwitchListTile(
              secondary: const Icon(Symbols.smart_display),
              title: Text(l10n.playbackAutoTrailersTitle),
              subtitle: Text(l10n.playbackAutoTrailersSub),
              value: autoPlayTrailers,
              onChanged: (val) {
                ref.read(userPreferencesProvider.notifier).setAutoPlayTrailers(val);
              },
            ),
          ],
        ),
        const SizedBox(height: 16),
        _AutoScrobbleSettingsCard(buildCard: _buildCard),
      ],
    );
  }
}

class _PlaybackPlatformRow extends StatefulWidget {
  final String title;
  final String subtitle;
  final String selectedValue;
  final List<AniDropdownItem<String>> items;
  final ValueChanged<String> onChanged;

  const _PlaybackPlatformRow({
    required this.title,
    required this.subtitle,
    required this.selectedValue,
    required this.items,
    required this.onChanged,
  });

  @override
  State<_PlaybackPlatformRow> createState() => _PlaybackPlatformRowState();
}

class _PlaybackPlatformRowState extends State<_PlaybackPlatformRow> {
  final AniDropdownController _controller = AniDropdownController();

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: const Icon(Symbols.live_tv),
      title: Text(widget.title),
      subtitle: Text(widget.subtitle),
      trailing: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 165),
        child: AniDropdown<String>(
          controller: _controller,
          value: widget.selectedValue,
          items: widget.items,
          menuHeader: widget.title,
          menuAlign: Alignment.centerRight,
          menuMinWidth: 230,
          height: 34,
          onChanged: widget.onChanged,
        ),
      ),
      onTap: _controller.toggle,
    );
  }
}

class _AutoScrobbleSettingsCard extends ConsumerWidget {
  final Widget Function(BuildContext context, {required List<Widget> children})
      buildCard;

  const _AutoScrobbleSettingsCard({required this.buildCard});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final prefs = ref.watch(userPreferencesProvider);
    final isAuthenticated = ref.watch(isAuthenticatedProvider);
    final scrobbleState = ref.watch(scrobbleProvider);
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isMobilePlatform = !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 8),
          child: Text(
            'Auto-Tracking & Scrobbling',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
              color: colorScheme.primary,
            ),
          ),
        ),
        buildCard(
          context,
          children: [
            SwitchListTile(
              secondary: const Icon(Symbols.podcasts),
              title: const Text('Auto-Update Watchlist Episodes'),
              subtitle: Text(
                isMobilePlatform
                    ? 'Sync watched episodes from linked media server webhooks or external clients (streams open in your external browser/app)'
                    : 'Track episodes via browser extension, webhooks, or desktop watcher',
              ),
              value: prefs.scrobbleEnabled,
              onChanged: (val) {
                ref.read(userPreferencesProvider.notifier).setScrobbleEnabled(val);
              },
            ),
            const Divider(height: 1, thickness: 0.5),
            ListTile(
              leading: const Icon(Symbols.percent),
              title: Text(
                'Completion Threshold (${prefs.scrobbleThresholdPercent.round()}%)',
              ),
              subtitle: Slider(
                value: prefs.scrobbleThresholdPercent.clamp(70.0, 95.0),
                min: 70,
                max: 95,
                divisions: 5,
                label: '${prefs.scrobbleThresholdPercent.round()}%',
                onChanged: prefs.scrobbleEnabled
                    ? (val) {
                        ref
                            .read(userPreferencesProvider.notifier)
                            .setScrobbleThresholdPercent(val);
                      }
                    : null,
              ),
            ),
            const Divider(height: 1, thickness: 0.5),
            SwitchListTile(
              secondary: const Icon(Symbols.done_all),
              title: const Text('Auto-Complete on Final Episode'),
              subtitle: const Text(
                'Automatically mark anime Completed when the last episode is scrobbled',
              ),
              value: prefs.scrobbleAutoComplete,
              onChanged: prefs.scrobbleEnabled
                  ? (val) {
                      ref
                          .read(userPreferencesProvider.notifier)
                          .setScrobbleAutoComplete(val);
                    }
                  : null,
            ),
            const Divider(height: 1, thickness: 0.5),
            SwitchListTile(
              secondary: const Icon(Symbols.replay),
              title: const Text('Track Rewatches Automatically'),
              subtitle: const Text(
                'Allow scrobbling episodes for already completed anime',
              ),
              value: prefs.scrobbleAllowRewatch,
              onChanged: prefs.scrobbleEnabled
                  ? (val) {
                      ref
                          .read(userPreferencesProvider.notifier)
                          .setScrobbleAllowRewatch(val);
                    }
                  : null,
            ),
            if (isAuthenticated) ...[
              const Divider(height: 1, thickness: 0.5),
              ListTile(
                leading: const Icon(Symbols.history),
                title: const Text('Scrobble Activity & Pending Matches'),
                subtitle: Text(
                  scrobbleState.pendingCount > 0
                      ? '${scrobbleState.pendingCount} pending title match(es) need review'
                      : '${scrobbleState.events.length} recent events recorded',
                ),
                trailing: const Icon(Symbols.chevron_right),
                onTap: () => ScrobbleActivitySheet.show(context),
              ),
              const Divider(height: 1, thickness: 0.5),
              ListTile(
                leading: const Icon(Symbols.key),
                title: const Text('Extension & Watcher Tokens'),
                subtitle: Text(
                  '${scrobbleState.tokens.where((t) => !t.isRevoked).length} active scoped token(s)',
                ),
                trailing: FilledButton.tonalIcon(
                  icon: const Icon(Symbols.add, size: 16),
                  label: const Text('New Token'),
                  onPressed: () => _createTokenDialog(context, ref),
                ),
              ),
              for (final tok in scrobbleState.tokens.where((t) => !t.isRevoked))
                ListTile(
                  dense: true,
                  contentPadding: const EdgeInsets.only(left: 56, right: 16),
                  title: Text(tok.name),
                  subtitle: Text('${tok.tokenPrefix}... • ${tok.scopes}'),
                  trailing: IconButton(
                    tooltip: 'Revoke token',
                    icon: Icon(Symbols.delete_outline, color: colorScheme.error),
                    onPressed: () async {
                      final ok = await ref
                          .read(scrobbleProvider.notifier)
                          .revokeToken(tok.id);
                      if (!context.mounted) return;
                      if (ok) {
                        InAppNotification.info(
                          context,
                          'Revoked token "${tok.name}".',
                        );
                      }
                    },
                  ),
                ),
              const Divider(height: 1, thickness: 0.5),
              ListTile(
                leading: const Icon(Symbols.webhook),
                title: const Text('Media Server Webhooks (Plex / Jellyfin / Emby)'),
                subtitle: Text(
                  '${scrobbleState.webhooks.length} configured webhook(s)',
                ),
                trailing: FilledButton.tonalIcon(
                  icon: const Icon(Symbols.add, size: 16),
                  label: const Text('Add Webhook'),
                  onPressed: () => _createWebhookDialog(context, ref),
                ),
              ),
              for (final wh in scrobbleState.webhooks)
                ListTile(
                  dense: true,
                  contentPadding: const EdgeInsets.only(left: 56, right: 16),
                  title: Text('${wh.label} (${wh.provider.toUpperCase()})'),
                  subtitle: Text(
                    wh.webhookPath,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: IconButton(
                    tooltip: 'Remove webhook',
                    icon: Icon(Symbols.delete_outline, color: colorScheme.error),
                    onPressed: () async {
                      final ok = await ref
                          .read(scrobbleProvider.notifier)
                          .deleteWebhook(wh.id);
                      if (!context.mounted) return;
                      if (ok) {
                        InAppNotification.info(
                          context,
                          'Removed webhook "${wh.label}".',
                        );
                      }
                    },
                  ),
                ),
            ],
          ],
        ),
      ],
    );
  }

  Future<void> _createTokenDialog(BuildContext context, WidgetRef ref) async {
    final nameCtrl = TextEditingController(text: 'Browser Extension');
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Create Scrobble Token'),
        content: TextField(
          controller: nameCtrl,
          decoration: const InputDecoration(
            labelText: 'Device / Client Name',
            hintText: 'e.g. Chrome Desktop or Windows Watcher',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Generate'),
          ),
        ],
      ),
    );
    final label = nameCtrl.text.trim();
    nameCtrl.dispose();
    if (confirmed != true || label.isEmpty || !context.mounted) return;

    final created = await ref
        .read(scrobbleProvider.notifier)
        .createToken(name: label, expiresInDays: 180);
    if (!context.mounted) return;
    if (created == null) {
      InAppNotification.error(
        context,
        ref.read(scrobbleProvider).error ?? 'Could not create token',
      );
      return;
    }

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Copy Your Scrobble Token'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'This scoped token is shown only once. Store it in your browser extension or desktop watcher.',
            ),
            const SizedBox(height: 12),
            SelectableText(
              created.rawToken,
              style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
            ),
          ],
        ),
        actions: [
          FilledButton.icon(
            icon: const Icon(Symbols.content_copy, size: 16),
            label: const Text('Copy Token'),
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: created.rawToken));
              if (ctx.mounted) Navigator.of(ctx).pop();
              if (context.mounted) {
                InAppNotification.success(
                  context,
                  'Scrobble token copied to clipboard.',
                );
              }
            },
          ),
        ],
      ),
    );
  }

  Future<void> _createWebhookDialog(BuildContext context, WidgetRef ref) async {
    String selectedProvider = 'plex';
    final labelCtrl = TextEditingController(text: 'Home Media Server');

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: const Text('Add Media Server Webhook'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                initialValue: selectedProvider,
                decoration: const InputDecoration(labelText: 'Server Provider'),
                items: const [
                  DropdownMenuItem(value: 'plex', child: Text('Plex')),
                  DropdownMenuItem(value: 'jellyfin', child: Text('Jellyfin')),
                  DropdownMenuItem(value: 'emby', child: Text('Emby')),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => selectedProvider = v);
                },
              ),
              const SizedBox(height: 12),
              TextField(
                controller: labelCtrl,
                decoration: const InputDecoration(labelText: 'Label'),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Create'),
            ),
          ],
        ),
      ),
    );
    final label = labelCtrl.text.trim();
    labelCtrl.dispose();
    if (confirmed != true || label.isEmpty || !context.mounted) return;

    final created = await ref
        .read(scrobbleProvider.notifier)
        .createWebhook(provider: selectedProvider, label: label);
    if (!context.mounted) return;
    if (created == null) {
      InAppNotification.error(
        context,
        ref.read(scrobbleProvider).error ?? 'Could not create webhook',
      );
      return;
    }

    final baseOrigin = AppConstants.apiBaseUrl.replaceFirst(RegExp(r'/api/v1/?$'), '');
    final fullUrl = '$baseOrigin${created.webhookPath}';

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Webhook Created'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Webhook URL:'),
            SelectableText(
              fullUrl,
              style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
            ),
            const SizedBox(height: 10),
            const Text('Signing Secret (shown once):'),
            SelectableText(
              created.secret,
              style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
            ),
          ],
        ),
        actions: [
          FilledButton.icon(
            icon: const Icon(Symbols.content_copy, size: 16),
            label: const Text('Copy URL & Secret'),
            onPressed: () async {
              await Clipboard.setData(
                ClipboardData(text: 'URL: $fullUrl\nSecret: ${created.secret}'),
              );
              if (ctx.mounted) Navigator.of(ctx).pop();
              if (context.mounted) {
                InAppNotification.success(
                  context,
                  'Webhook URL and signing secret copied.',
                );
              }
            },
          ),
        ],
      ),
    );
  }
}
