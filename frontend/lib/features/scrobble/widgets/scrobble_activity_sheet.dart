import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:anitrack/core/utils/screen_context.dart';
import 'package:anitrack/features/scrobble/models/scrobble_models.dart';
import 'package:anitrack/features/scrobble/providers/scrobble_provider.dart';
import 'package:anitrack/shared/design_system/design_system.dart';

class ScrobbleActivitySheet extends ConsumerWidget {
  const ScrobbleActivitySheet({super.key});

  static Future<void> show(BuildContext context) {
    final isWide = ScreenContext.of(context).isDesktop;
    if (isWide) {
      return showDialog<void>(
        context: context,
        builder: (_) => Dialog(
          insetPadding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680, maxHeight: 680),
            child: const ScrobbleActivitySheet(),
          ),
        ),
      );
    }
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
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
                      borderRadius: BorderRadius.circular(12),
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

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(12),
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
                Chip(
                  label: Text(event.provider.toUpperCase()),
                  visualDensity: VisualDensity.compact,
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
                  return ActionChip(
                    avatar: const Icon(Symbols.check_circle, size: 16),
                    label: Text(
                      '${cand.titleEnglish ?? cand.titleRomaji} ($pct%)',
                    ),
                    onPressed: () async {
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
              child: TextButton.icon(
                icon: const Icon(Symbols.edit, size: 16),
                label: const Text('Enter Anime ID'),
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
    final selectedId = await showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Link Pending Scrobble'),
        content: TextField(
          controller: controller,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            labelText: 'AniTrack Anime ID',
            hintText: 'e.g. 42',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final parsed = int.tryParse(controller.text.trim());
              if (parsed != null && parsed > 0) {
                Navigator.of(ctx).pop(parsed);
              }
            },
            child: const Text('Link & Update'),
          ),
        ],
      ),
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
      'APPLIED' => Colors.green,
      'REVERTED' => Colors.orange,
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
