import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/constants/app_spacing.dart';
import 'package:anitrack/core/theme/app_colors.dart';
import 'package:anitrack/core/theme/app_transitions.dart';
import 'package:anitrack/core/utils/screen_context.dart';
import 'package:anitrack/features/scrobble/models/scrobble_models.dart';
import 'package:anitrack/features/scrobble/providers/scrobble_provider.dart';
import 'package:anitrack/shared/design_system/design_system.dart';
import 'package:anitrack/shared/widgets/glass_container.dart';

class ScrobbleActivitySheet extends ConsumerWidget {
  const ScrobbleActivitySheet({super.key});

  static Future<void> show(BuildContext context) {
    final isWide = ScreenContext.of(context).isDesktop;
    final glassEnabled = AniSurfaceStyle.isGlassEnabled(context);
    if (isWide) {
      return showAniDialog<void>(
        context: context,
        blurSigma: glassEnabled ? 10.0 : 0.0,
        barrierColor: Colors.black.withValues(alpha: 0.54),
        builder: (_) => Dialog(
          backgroundColor: Colors.transparent,
          elevation: 0,
          insetPadding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680, maxHeight: 680),
            child: const ScrobbleActivitySheet(),
          ),
        ),
      );
    }
    return showAniModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      blurSigma: glassEnabled ? 8.0 : 0.0,
      builder: (_) => const SizedBox(
        height: 580,
        child: ScrobbleActivitySheet(),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(scrobbleProvider);
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final pending = state.events
        .where((e) => e.status == 'PENDING_CONFIRMATION')
        .toList();
    final history = state.events
        .where((e) => e.status != 'PENDING_CONFIRMATION')
        .toList();

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        title: const Text('Auto-Tracking Activity'),
        actions: [
          IconButton(
            tooltip: 'Refresh activity',
            icon: const Icon(Symbols.refresh),
            onPressed: () => ref.read(scrobbleProvider.notifier).refreshAll(),
          ),
        ],
      ),
      body: state.isLoading && state.events.isEmpty
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (pending.isNotEmpty) ...[
                  Text(
                    'Pending Matches (${pending.length})',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: colorScheme.primary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  for (final ev in pending) _PendingEventCard(event: ev),
                  const SizedBox(height: 16),
                ],
                Text(
                  'Recent Scrobble Events',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                if (history.isEmpty && pending.isEmpty)
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: colorScheme.surfaceContainerHighest
                          .withValues(alpha: 0.35),
                      borderRadius: AniSurfaceStyle.panelBorderRadiusOf(context),
                    ),
                    child: Column(
                      children: [
                        Icon(
                          Symbols.podcasts,
                          size: 32,
                          color: colorScheme.onSurfaceVariant,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'No auto-tracked episodes yet',
                          style: theme.textTheme.titleSmall,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Connect the browser extension, a Plex/Jellyfin webhook, or watch via the in-app stream player.',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  for (final ev in history) _HistoryEventTile(event: ev),
              ],
            ),
    );
  }
}

class _PendingEventCard extends ConsumerWidget {
  final ScrobbleEventItem event;

  const _PendingEventCard({required this.event});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: GlassContainer(
        enableBlur: false,
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Symbols.link, size: 18, color: colorScheme.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '${event.rawTitle} • Ep ${event.parsedEpisode}',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.7),
                    borderRadius: AniSurfaceStyle.chipBorderRadiusOf(context),
                  ),
                  child: Text(
                    event.provider.toUpperCase(),
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
            if (event.reason != null) ...[
              const SizedBox(height: 4),
              Text(
                event.reason!,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            ],
            const SizedBox(height: 10),
            if (event.candidates.isEmpty)
              Text(
                'No automatic candidates matched. Link by AniTrack Anime ID below:',
                style: theme.textTheme.bodySmall,
              )
            else
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: event.candidates.map((cand) {
                  final pct = (cand.score * 100).round();
                  return AniFilterChip(
                    icon: Symbols.check_circle,
                    label: '${cand.titleEnglish ?? cand.titleRomaji} ($pct%)',
                    onTap: () async {
                      final ok = await ref
                          .read(scrobbleProvider.notifier)
                          .confirmPendingEvent(
                            eventId: event.id,
                            animeId: cand.animeId,
                          );
                      if (!context.mounted) return;
                      if (ok) {
                        InAppNotification.success(
                          context,
                          'Linked and updated Ep ${event.parsedEpisode}.',
                        );
                      } else {
                        InAppNotification.error(
                          context,
                          ref.read(scrobbleProvider).error ??
                              'Failed to confirm match',
                        );
                      }
                    },
                  );
                }).toList(),
              ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: AniButton.ghost(
                size: AniButtonSize.small,
                icon: Symbols.edit,
                label: 'Enter Anime ID',
                onPressed: () => _promptManualId(context, ref),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _promptManualId(BuildContext context, WidgetRef ref) async {
    final controller = TextEditingController();
    final selectedId = await AniDialog.show<int>(
      context: context,
      icon: Symbols.link,
      title: 'Link Pending Scrobble',
      maxWidth: 400,
      child: Builder(
        builder: (dialogCtx) => AniTextField(
          controller: controller,
          labelText: 'AniTrack Anime ID',
          hintText: 'e.g. 42',
          keyboardType: TextInputType.number,
          prefixIcon: Symbols.tag,
          onSubmitted: (val) {
            final parsed = int.tryParse(val.trim());
            if (parsed != null && parsed > 0) {
              AniDialog.pop<int>(dialogCtx, parsed);
            }
          },
        ),
      ),
      actionsBuilder: (ctx) => [
        AniButton.ghost(
          label: 'Cancel',
          onPressed: () => AniDialog.pop<int>(ctx),
        ),
        AniButton.primary(
          icon: Symbols.link,
          label: 'Link & Update',
          onPressed: () {
            final parsed = int.tryParse(controller.text.trim());
            if (parsed != null && parsed > 0) {
              AniDialog.pop<int>(ctx, parsed);
            }
          },
        ),
      ],
    );
    controller.dispose();
    if (selectedId == null || !context.mounted) return;
    final ok = await ref.read(scrobbleProvider.notifier).confirmPendingEvent(
          eventId: event.id,
          animeId: selectedId,
        );
    if (!context.mounted) return;
    if (ok) {
      InAppNotification.success(
        context,
        'Linked Anime #$selectedId and saved provider mapping.',
      );
    } else {
      InAppNotification.error(
        context,
        ref.read(scrobbleProvider).error ?? 'Failed to link anime ID',
      );
    }
  }
}

class _HistoryEventTile extends ConsumerWidget {
  final ScrobbleEventItem event;

  const _HistoryEventTile({required this.event});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isApplied = event.status == 'APPLIED';
    final statusColor = switch (event.status) {
      'APPLIED' => AppColors.adaptAccent(context, const Color(0xFF10B981)),
      'REVERTED' => AppColors.adaptAccent(context, const Color(0xFFF59E0B)),
      'IGNORED_BELOW_THRESHOLD' => colorScheme.onSurfaceVariant,
      'IGNORED_DUPLICATE' => colorScheme.onSurfaceVariant,
      _ => colorScheme.error,
    };

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: Icon(
          isApplied ? Symbols.task_alt : Symbols.history,
          color: statusColor,
        ),
        title: Text(
          event.animeTitle ?? event.rawTitle,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        subtitle: Text(
          '${event.provider.toUpperCase()} • Ep ${event.appliedEpisode ?? event.parsedEpisode} • ${event.status}',
          style: theme.textTheme.bodySmall?.copyWith(color: statusColor),
        ),
        trailing: isApplied
            ? TextButton.icon(
                icon: const Icon(Symbols.undo, size: 16),
                label: const Text('Undo'),
                onPressed: () async {
                  final ok = await ref
                      .read(scrobbleProvider.notifier)
                      .revertEvent(event.id);
                  if (!context.mounted) return;
                  if (ok) {
                    InAppNotification.info(
                      context,
                      'Reverted episode update.',
                    );
                  } else {
                    InAppNotification.error(
                      context,
                      ref.read(scrobbleProvider).error ??
                          'Could not revert scrobble event',
                    );
                  }
                },
              )
            : null,
      ),
    );
  }
}
