import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/constants/app_constants.dart';
import 'package:anitrack/core/l10n/app_locale.dart';
import 'package:anitrack/core/providers/feature_flags_provider.dart';
import 'package:anitrack/core/providers/user_preferences_provider.dart';
import 'package:anitrack/features/auth/providers/auth_state_provider.dart';
import 'package:anitrack/features/scrobble/providers/scrobble_provider.dart';
import 'package:anitrack/features/scrobble/widgets/scrobble_activity_sheet.dart';
import 'package:anitrack/features/settings/utils/setting_availability.dart';
import 'package:anitrack/shared/design_system/design_system.dart';

class PlaybackSettingsSection extends ConsumerWidget {
  const PlaybackSettingsSection({super.key});

  String _coverDubLabel(String code) {
    return switch (code) {
      'HI' => 'Hindi (HI)',
      'EN' => 'English (EN)',
      'TA' => 'Tamil (TA)',
      'TE' => 'Telugu (TE)',
      'JA' => 'Japanese (JA)',
      'off' => 'Off (Hide)',
      _ => 'All Regional Dubs',
    };
  }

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
    final flags = ref.watch(featureFlagsProvider);
    final preferredStreaming = prefs.preferredStreaming;
    final coverDubLanguage = prefs.coverDubLanguage;
    final autoPlayTrailers = prefs.autoPlayTrailers;
    final showTrailerSetting = SettingAvailability.isAutoPlayTrailersAvailable(flags);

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
            _PlaybackPlatformRow(
              leadingIcon: Symbols.subtitles,
              title: 'Cover Dub Language Badge',
              subtitle: _coverDubLabel(coverDubLanguage),
              selectedValue: coverDubLanguage,
              items: const [
                AniDropdownItem<String>(
                  value: 'all',
                  label: 'All Regional Dubs',
                  sublabel: 'Show all available dub codes',
                  icon: Symbols.translate,
                ),
                AniDropdownItem<String>(
                  value: 'HI',
                  label: 'Hindi (HI)',
                  sublabel: 'Show HI only when Hindi dub exists',
                  icon: Symbols.record_voice_over,
                ),
                AniDropdownItem<String>(
                  value: 'EN',
                  label: 'English (EN)',
                  sublabel: 'Show EN only when English dub exists',
                  icon: Symbols.record_voice_over,
                ),
                AniDropdownItem<String>(
                  value: 'TA',
                  label: 'Tamil (TA)',
                  sublabel: 'Show TA only when Tamil dub exists',
                  icon: Symbols.record_voice_over,
                ),
                AniDropdownItem<String>(
                  value: 'TE',
                  label: 'Telugu (TE)',
                  sublabel: 'Show TE only when Telugu dub exists',
                  icon: Symbols.record_voice_over,
                ),
                AniDropdownItem<String>(
                  value: 'JA',
                  label: 'Japanese (JA)',
                  sublabel: 'Show JA only when Japanese audio exists',
                  icon: Symbols.record_voice_over,
                ),
                AniDropdownItem<String>(
                  value: 'off',
                  label: 'Off (Hide)',
                  sublabel: 'Hide language badge on covers',
                  icon: Symbols.visibility_off,
                ),
              ],
              onChanged: (selected) {
                ref.read(userPreferencesProvider.notifier).setCoverDubLanguage(selected);
              },
            ),
            if (showTrailerSetting) ...[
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
          ],
        ),
        const SizedBox(height: 16),
        _AutoScrobbleSettingsCard(buildCard: _buildCard),
      ],
    );
  }
}

class _PlaybackPlatformRow extends StatefulWidget {
  final IconData leadingIcon;
  final String title;
  final String subtitle;
  final String selectedValue;
  final List<AniDropdownItem<String>> items;
  final ValueChanged<String> onChanged;

  const _PlaybackPlatformRow({
    this.leadingIcon = Symbols.live_tv,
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
      leading: Icon(widget.leadingIcon),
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
              if (SettingAvailability.supportsExtensionAndWatcherTokens()) ...[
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
              ],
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
    final confirmed = await AniDialog.show<bool>(
      context: context,
      icon: Symbols.key,
      title: 'Create Scrobble Token',
      maxWidth: 420,
      child: Builder(
        builder: (dialogCtx) => AniTextField(
          controller: nameCtrl,
          labelText: 'Device / Client Name',
          hintText: 'e.g. Chrome Desktop or Windows Watcher',
          prefixIcon: Symbols.devices,
          onSubmitted: (_) => AniDialog.pop<bool>(dialogCtx, true),
        ),
      ),
      actionsBuilder: (ctx) => [
        AniButton.ghost(
          label: 'Cancel',
          onPressed: () => AniDialog.pop<bool>(ctx, false),
        ),
        AniButton.primary(
          icon: Symbols.add,
          label: 'Generate',
          onPressed: () => AniDialog.pop<bool>(ctx, true),
        ),
      ],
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

    await AniDialog.show<void>(
      context: context,
      icon: Symbols.key,
      title: 'Copy Your Scrobble Token',
      maxWidth: 440,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'This scoped token is shown only once. Store it in your browser extension or desktop watcher.',
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: AppSurfaces.panelDecoration(context),
            child: SelectableText(
              created.rawToken,
              style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
            ),
          ),
        ],
      ),
      actionsBuilder: (ctx) => [
        AniButton.primary(
          icon: Symbols.content_copy,
          label: 'Copy Token',
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: created.rawToken));
            if (ctx.mounted) AniDialog.pop<void>(ctx);
            if (context.mounted) {
              InAppNotification.success(
                context,
                'Scrobble token copied to clipboard.',
              );
            }
          },
        ),
      ],
    );
  }

  Future<void> _createWebhookDialog(BuildContext context, WidgetRef ref) async {
    String selectedProvider = 'plex';
    final labelCtrl = TextEditingController(text: 'Home Media Server');

    final confirmed = await AniDialog.show<bool>(
      context: context,
      icon: Symbols.webhook,
      title: 'Add Media Server Webhook',
      maxWidth: 420,
      child: StatefulBuilder(
        builder: (ctx, setState) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AniDropdown<String>(
              value: selectedProvider,
              prefixIcon: Symbols.dns,
              menuHeader: 'Server Provider',
              items: const [
                AniDropdownItem(value: 'plex', label: 'Plex'),
                AniDropdownItem(value: 'jellyfin', label: 'Jellyfin'),
                AniDropdownItem(value: 'emby', label: 'Emby'),
              ],
              onChanged: (v) => setState(() => selectedProvider = v),
            ),
            const SizedBox(height: 12),
            AniTextField(
              controller: labelCtrl,
              labelText: 'Label',
              hintText: 'Home Media Server',
              prefixIcon: Symbols.label,
              onSubmitted: (_) => AniDialog.pop<bool>(ctx, true),
            ),
          ],
        ),
      ),
      actionsBuilder: (ctx) => [
        AniButton.ghost(
          label: 'Cancel',
          onPressed: () => AniDialog.pop<bool>(ctx, false),
        ),
        AniButton.primary(
          icon: Symbols.add,
          label: 'Create',
          onPressed: () => AniDialog.pop<bool>(ctx, true),
        ),
      ],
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

    final baseOrigin = AppConstants.effectiveApiBaseUrl.replaceFirst(RegExp(r'/api/v1/?$'), '');
    final fullUrl = '$baseOrigin${created.webhookPath}';

    await AniDialog.show<void>(
      context: context,
      icon: Symbols.webhook,
      title: 'Webhook Created',
      maxWidth: 460,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('Webhook URL:', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12)),
          const SizedBox(height: 4),
          Container(
            padding: const EdgeInsets.all(8),
            decoration: AppSurfaces.panelDecoration(context),
            child: SelectableText(
              fullUrl,
              style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
            ),
          ),
          const SizedBox(height: 10),
          const Text('Signing Secret (shown once):', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12)),
          const SizedBox(height: 4),
          Container(
            padding: const EdgeInsets.all(8),
            decoration: AppSurfaces.panelDecoration(context),
            child: SelectableText(
              created.secret,
              style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
            ),
          ),
        ],
      ),
      actionsBuilder: (ctx) => [
        AniButton.primary(
          icon: Symbols.content_copy,
          label: 'Copy URL & Secret',
          onPressed: () async {
            await Clipboard.setData(
              ClipboardData(text: 'URL: $fullUrl\nSecret: ${created.secret}'),
            );
            if (ctx.mounted) AniDialog.pop<void>(ctx);
            if (context.mounted) {
              InAppNotification.success(
                context,
                'Webhook URL and signing secret copied.',
              );
            }
          },
        ),
      ],
    );
  }
}
